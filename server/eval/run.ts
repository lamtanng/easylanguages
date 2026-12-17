// Sends every JPEG/PNG in a folder to a running server and writes a report
// for human review (spec 18.2: are labels, boxes, phrases and IPA right?).
//
//   SERVER_URL=http://localhost:8080 npm run eval -- ./photos ./report.md
//
// It registers a fresh install for each run. If the server enforces a daily
// limit, raise LESSONS_PER_DAY on a test server first.
import { randomBytes } from 'node:crypto';
import { existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { extname, join } from 'node:path';

const server = (process.env.SERVER_URL ?? 'http://localhost:8080').replace(/\/+$/, '');
const [folder, output = 'eval-report.md'] = process.argv.slice(2);
if (!folder) {
  console.error('Usage: npm run eval -- <photo-folder> [report.md]');
  process.exit(1);
}

const files = readdirSync(folder)
  .filter((f) => ['.jpg', '.jpeg', '.png'].includes(extname(f).toLowerCase()))
  .sort();

const install = (await (await fetch(`${server}/v1/installs`, { method: 'POST' })).json()) as {
  token: string;
};

// Optional ground truth: <folder>/labels.json, made by hand (see eval/label.html):
//   { "images-1.jpg": [ { "word": "stool", "box": [left, top, width, height] } ] }
// A model point counts as on target when it falls inside the labelled box of
// the same word. Words without a label are not scored.
type Label = { word: string; box: [number, number, number, number] };
const labelFile = join(folder, 'labels.json');
const labels: Record<string, Label[]> = existsSync(labelFile)
  ? JSON.parse(readFileSync(labelFile, 'utf8'))
  : {};
let scored = 0;
let onTarget = 0;

function score(file: string, o: { word: string; point: { x: number; y: number } }): string {
  // An object can be labelled several times (e.g. three stools): any box counts.
  const boxes = (labels[file] ?? []).filter((l) => l.word.toLowerCase() === o.word.toLowerCase());
  if (boxes.length === 0) return '';
  const hit = boxes.some(({ box: [l, t, w, h] }) => o.point.x >= l && o.point.x <= l + w && o.point.y >= t && o.point.y <= t + h);
  scored++;
  if (hit) onTarget++;
  return hit ? ' ✅ on target' : ' ❌ off target';
}

let ok = 0;
const rows: string[] = [];
const latencies: number[] = [];
for (const file of files) {
  const form = new FormData();
  form.append('requestId', randomBytes(12).toString('hex'));
  const mime = extname(file).toLowerCase() === '.png' ? 'image/png' : 'image/jpeg';
  form.append('image', new Blob([readFileSync(join(folder, file))], { type: mime }), file);
  const started = Date.now();
  const res = await fetch(`${server}/v1/lessons`, {
    method: 'POST',
    headers: { authorization: `Bearer ${install.token}` },
    body: form,
  });
  const ms = Date.now() - started;
  const body = (await res.json()) as any;
  if (res.ok) {
    ok++;
    latencies.push(ms);
    const objects = body.lesson.objects as any[];
    rows.push(
      `## ${file}\n\n${ms} ms · ${objects.length} objects\n\n` +
        objects
          .map(
            (o) =>
              `- **${o.word}** (${o.wordMeaning}) ${o.wordIpa} · point ` +
              `${o.point.x.toFixed(2)}, ${o.point.y.toFixed(2)}${score(file, o)}\n` +
              o.phrases
                .map((p: any) => `  - ${p.focus ? '★ ' : ''}${p.english} — ${p.meaning} ${p.ipa}`)
                .join('\n'),
          )
          .join('\n') +
        `\n\n> ${body.lesson.paragraph.sentences.map((s: any) => s.english).join(' ')}\n\n` +
        '- [ ] labels correct  - [ ] points on the objects  - [ ] phrases natural  - [ ] IPA right  - [ ] paragraph OK\n',
    );
  } else {
    rows.push(`## ${file}\n\n**${res.status} ${body?.error?.code}** after ${ms} ms\n`);
  }
  console.log(`${file}: ${res.status} ${ms} ms`);
}

latencies.sort((a, b) => a - b);
const p95 = latencies[Math.min(latencies.length - 1, Math.floor(latencies.length * 0.95))];
writeFileSync(
  output,
  `# Eval report\n\n${ok}/${files.length} lessons created` +
    (p95 !== undefined ? ` · p95 latency ${p95} ms` : '') +
    (scored > 0 ? ` · points on target ${onTarget}/${scored}` : '') +
    '\n\nThe checkboxes are for a human reviewer; this script cannot judge correctness.\n\n' +
    rows.join('\n'),
);
if (scored > 0) console.log(`Points on target: ${onTarget}/${scored}`);
console.log(`Wrote ${output}`);
