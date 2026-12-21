// Runs the real lesson prompt against several models on the photos in a
// folder and compares them: did the answer pass validation, how long and how
// many tokens did it take, do the points fall on hand-labelled boxes
// (<folder>/labels.json), and what words/phrases came back.
//
//   npm run compare -- ./photos model-a model-b ...
//   EXTRA_BODY='{"reasoning_effort":"low"}' npm run compare -- ./photos gemini/gemini-3-flash-preview
//
// Each model gets one attempt per photo, no repair, so "valid" means valid on
// the first try. Uses ROUTER_BASE_URL / ROUTER_API_KEY from .env.
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { extname, join } from 'node:path';
import { modelLessonJsonSchema, ModelLessonSchema } from '../src/schema.js';
import { lessonSystemPrompt, lessonUserMessage } from '../src/prompts.js';
import { prepareImage } from '../src/image.js';
import { HttpRouterClient } from '../src/router-client.js';
import { extractJson } from '../src/router-client.js';
import { coerceLesson, lessonProblems, normalize, phraseIssues, type PhraseIssue } from '../src/validate.js';

process.loadEnvFile('.env');
const base = (process.env.ROUTER_BASE_URL ?? '').trim().replace(/\/+$/, '');
const key = (process.env.ROUTER_API_KEY ?? '').trim();
const extra = process.env.EXTRA_BODY ? (JSON.parse(process.env.EXTRA_BODY) as Record<string, unknown>) : undefined;
const [folder, ...models] = process.argv.slice(2);
if (!folder || models.length === 0) {
  console.error('Usage: npm run compare -- <photo-folder> <model> [<model> ...]');
  process.exit(1);
}

type Label = { word: string; box: [number, number, number, number] };
const labels: Record<string, Label[]> = existsSync(join(folder, 'labels.json'))
  ? JSON.parse(readFileSync(join(folder, 'labels.json'), 'utf8'))
  : {};
const alias: Record<string, string> = { bike: 'bicycle' };
const canon = (w: string) => alias[w.toLowerCase()] ?? w.toLowerCase();

const files = readdirSync(folder)
  .filter((f) => ['.jpg', '.jpeg', '.png'].includes(extname(f).toLowerCase()))
  .sort();

interface Row {
  model: string;
  file: string;
  status: string;
  ms: number;
  tokensIn?: number;
  tokensOut?: number;
  hits: number;
  scored: number;
  objects: string;
  /** Object count, phrases that are only an adjective plus a noun, and a readable dump. */
  count: number;
  issues: Record<PhraseIssue, number>;
  detail: string;
  problems: string[];
}
const rows: Row[] = [];
const router = new HttpRouterClient(base, key);

for (const model of models) {
  for (const file of files) {
    // The same preparation as the server (upright by EXIF, no metadata), so the
    // models see exactly what they see in production.
    const prepared = await prepareImage(readFileSync(join(folder, file)));
    if (!prepared) {
      console.log(`${model.padEnd(36)} ${file.padEnd(14)} skipped: not a readable JPEG or PNG`);
      continue;
    }
    const dataUrl = `data:${prepared.mime};base64,${prepared.data.toString('base64')}`;
    const started = Date.now();
    const row: Row = { model, file, status: '', ms: 0, hits: 0, scored: 0, objects: '', count: 0, issues: { filler: 0, formulaic: 0, 'bare-place': 0, 'place-adjective': 0, 'off-topic': 0, length: 0 }, detail: '', problems: [] };
    try {
      const answer = await router.complete({
        model,
        messages: [
          { role: 'system', content: lessonSystemPrompt(8) },
          lessonUserMessage(dataUrl),
        ],
        schemaName: 'lesson',
        schema: modelLessonJsonSchema,
        signal: AbortSignal.timeout(90_000),
        extra,
      });
      row.ms = Date.now() - started;
      row.tokensIn = answer.promptTokens;
      row.tokensOut = answer.completionTokens;
      try {
        const parsed = ModelLessonSchema.parse(coerceLesson(extractJson(answer.text)));
        const lesson = normalize(parsed, 8);
        const problems = lessonProblems(lesson, 8);
        row.status = problems.length === 0 ? 'valid' : `invalid (${problems.length})`;
        row.count = lesson.objects.length;
        row.problems = problems;
        for (const o of lesson.objects) {
          for (const p of o.phrases) for (const issue of phraseIssues(p.english, o.word)) row.issues[issue]++;
        }
        row.detail =
          (lesson.scene ? `    scene: ${lesson.scene.english} / ${lesson.scene.vietnamese}\n` : '') +
          lesson.objects
            .map((o) => `    - ${o.word}: ★ ${o.phrases.find((p) => p.focus)?.english} | ${o.phrases.find((p) => !p.focus)?.english}`)
            .join('\n') +
          '\n    > ' + lesson.paragraph.sentences.map((x) => x.english).join(' ');
        row.objects = lesson.objects
          .map((o) => {
            const boxes = (labels[file] ?? []).filter((l) => canon(l.word) === canon(o.word));
            let mark = '';
            if (boxes.length > 0) {
              row.scored++;
              const hit = boxes.some(
                ({ box: [l, t, w, h] }) =>
                  o.point.x >= l && o.point.x <= l + w && o.point.y >= t && o.point.y <= t + h,
              );
              if (hit) row.hits++;
              mark = hit ? '✅' : '❌';
            }
            const focus = o.phrases.find((p) => p.focus)?.english ?? '?';
            return `${o.word} (${o.point.x.toFixed(2)},${o.point.y.toFixed(2)})${mark} «${focus}»`;
          })
          .join(' · ');
      } catch {
        row.status = 'unparseable';
      }
    } catch (error) {
      row.ms = Date.now() - started;
      row.status = `error: ${error instanceof Error ? error.message : String(error)}`.slice(0, 60);
    }
    console.log(
      `${model.padEnd(36)} ${file.padEnd(14)} ${row.status.padEnd(14)} ${String(row.ms).padStart(6)} ms  ` +
        `in ${row.tokensIn ?? '-'} out ${row.tokensOut ?? '-'}  on target ${row.hits}/${row.scored}`,
    );
    if (row.objects) console.log(`    ${row.objects}`);
    if (process.env.VERBOSE && row.detail) console.log(row.detail);
    for (const problem of row.problems) console.log(`    ! ${problem}`);
    rows.push(row);
  }
}

console.log('\n=== Summary (points on hand-labelled objects, first try, no repair) ===');
for (const model of models) {
  const mine = rows.filter((r) => r.model === model);
  const hits = mine.reduce((n, r) => n + r.hits, 0);
  const scored = mine.reduce((n, r) => n + r.scored, 0);
  const valid = mine.filter((r) => r.status === 'valid').length;
  const ms = mine.filter((r) => r.ms > 0).map((r) => r.ms);
  const avg = ms.length ? Math.round(ms.reduce((a, b) => a + b, 0) / ms.length) : 0;
  const tin = mine.reduce((n, r) => n + (r.tokensIn ?? 0), 0);
  const okRows = mine.filter((r) => r.count > 0);
  const avgObjects = okRows.length ? (okRows.reduce((n, r) => n + r.count, 0) / okRows.length).toFixed(1) : '-';
  const bad = (k: PhraseIssue) => mine.reduce((n, r) => n + r.issues[k], 0);
  const phrases = okRows.reduce((n, r) => n + r.count * 2, 0);
  console.log(
    `${model.padEnd(36)} valid ${valid}/${mine.length}  on target ${hits}/${scored}  avg ${avg} ms  objects/photo ${avgObjects}  phrases: filler ${bad('filler')} formulaic ${bad('formulaic')} bare-place ${bad('bare-place')} off-topic ${bad('off-topic')} length ${bad('length')} of ${phrases}  prompt tokens ${tin}`,
  );
}
