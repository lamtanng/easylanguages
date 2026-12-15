// Sends every JPEG/PNG in a folder to a running server and writes a report
// for human review (spec 18.2: are labels, boxes, phrases and IPA right?).
//
//   SERVER_URL=http://localhost:8080 npm run eval -- ./photos ./report.md
//
// It registers a fresh install for each run. If the server enforces a daily
// limit, raise LESSONS_PER_DAY on a test server first.
import { randomBytes } from 'node:crypto';
import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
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
              `- **${o.word}** (${o.wordMeaning}) ${o.wordIpa} · box ` +
              `${[o.box.left, o.box.top, o.box.width, o.box.height].map((n: number) => n.toFixed(2)).join(', ')}\n` +
              o.phrases
                .map((p: any) => `  - ${p.focus ? '★ ' : ''}${p.english} — ${p.meaning} ${p.ipa}`)
                .join('\n'),
          )
          .join('\n') +
        `\n\n> ${body.lesson.paragraph.sentences.map((s: any) => s.english).join(' ')}\n\n` +
        '- [ ] labels correct  - [ ] boxes OK (IoU ≥ 0.5)  - [ ] phrases natural  - [ ] IPA right  - [ ] paragraph OK\n',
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
    '\n\nThe checkboxes are for a human reviewer; this script cannot judge correctness.\n\n' +
    rows.join('\n'),
);
console.log(`Wrote ${output}`);
