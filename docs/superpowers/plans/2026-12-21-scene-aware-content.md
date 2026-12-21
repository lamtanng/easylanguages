# Scene-aware content Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Lesson words, phrases and paragraph follow the scene of the photo, and the server returns a `scene` for later use as the lesson title.

**Architecture:** One vision call (no extra calls). The model names the scene first, then picks meanings and phrases typical of that scene for objects really visible. `scene` is optional everywhere so old clients and stored lessons keep working. Weak phrases are caught by the validator as soft problems: they trigger the existing single repair but never fail a lesson.

**Tech Stack:** Node, TypeScript, Hono, zod, vitest (all in `server/`).

**Spec:** `docs/superpowers/specs/2026-12-21-scene-aware-content-design.md`

## Global Constraints

- Server only: no change to `lib/` (Flutter), audio, quota or auth.
- No additional model calls (no two-step generation, no model re-grading).
- `scene` is optional in the response (`LessonContent.scene?`) and in `/v1/lessons/paragraph` requests.
- Phrases: about what people usually do in the scene, only with objects visible in the photo; never claim an event is happening in the photo.
- Vietnamese must be natural ("xem điện thoại", not "kiểm tra điện thoại" for looking at a phone).
- Run from `server/`: `npm test` (115 tests must still pass, plus new ones) and `npx tsc --noEmit` clean.

## Review Focus

- Old model answers without `scene`: must still parse and normalize (no `scene` key in output).
- `scene` with empty or whitespace strings: treated as absent.
- A lesson whose only problems are weak phrases after the repair: is accepted, not rejected with 422.
- Fixed expressions ("at the table", "by the window") must not be flagged as weak.
- `/v1/lessons/paragraph` without `scene`: behaves exactly as before.

---

### Task 1: `scene` in schema and normalize

**Files:**
- Modify: `server/src/schema.ts` (ModelLessonSchema, LessonContent)
- Modify: `server/src/validate.ts` (`normalize`)
- Test: `server/test/validate.test.ts`

**Interfaces:**
- Produces: `ModelLesson.scene?: { english: string; vietnamese: string }`; `LessonContent.scene?: Scene` where `export interface Scene { english: string; vietnamese: string }` in `schema.ts`. `normalize(model, maxObjects)` keeps its signature and returns `scene` only when both strings are non-empty after `clean`.

- [ ] **Step 1: Write failing tests** in `validate.test.ts`: `normalize keeps a trimmed scene` (input `{english:' a home workspace ', vietnamese:'Góc làm việc tại nhà'}` gives `english === 'a home workspace'`); `normalize omits scene when missing or blank` (`'scene' in out === false` for both undefined and `{english:' ',vietnamese:''}`).
- [ ] **Step 2: Run** `npx vitest run test/validate.test.ts` — expect FAIL.
- [ ] **Step 3: Implement.** `scene: z.object({ english: text, vietnamese: text }).optional()` in `ModelLessonSchema`; add `Scene` and `LessonContent.scene?`; spread `scene` into the `normalize` result only when valid.
- [ ] **Step 4: Run** the same command plus `npx tsc --noEmit` — expect PASS.
- [ ] **Step 5: Commit** `git commit -m "Add an optional scene to the lesson contract"`.

### Task 2: Weak-phrase detection as soft problems

**Files:**
- Modify: `server/src/validate.ts` (`PhraseIssue`, `phraseIssues`, `lessonProblems`, new `QUALITY_PROBLEM`)
- Modify: `server/src/service.ts` (`salvage` in `createLesson`)
- Test: `server/test/validate.test.ts`, `server/test/app.test.ts`

**Interfaces:**
- Produces: `PhraseIssue` gains `'place-adjective'` (preposition + article + adjective + noun, e.g. "in a black shirt", using the adjective list of `FILLER_PHRASE`); `export const QUALITY_PROBLEM = 'Weak phrase'`; `lessonProblems` appends, for every phrase with `bare-place`, `place-adjective`, `filler` or `formulaic`, a problem starting with `QUALITY_PROBLEM` and naming the phrase and the reason (so the repair prompt can act on it).
- Consumes: `phraseIssues(phrase, word)` as it exists.

- [ ] **Step 1: Write failing tests.** In `validate.test.ts`: `phraseIssues("in a black shirt","shirt")` contains `'place-adjective'`; `"on the laptop"` contains `'bare-place'`; `"at the table"`, `"by the window"`, `"put on a shirt"` return no issues; `lessonProblems` for a lesson with "on the laptop" returns a problem starting with `QUALITY_PROBLEM`. In `app.test.ts`: a fake model that returns weak phrases on both attempts still yields a 200 lesson (salvage accepts), while a model that fixes them on repair yields the repaired phrases.
- [ ] **Step 2: Run** `npx vitest run test/validate.test.ts test/app.test.ts` — expect FAIL.
- [ ] **Step 3: Implement** the new issue and the problems in `lessonProblems`. In `service.ts` `salvage`: if every problem starts with `QUALITY_PROBLEM`, return `draft` unchanged; keep the focus-phrase salvage; any mix of other problems returns `null`.
- [ ] **Step 4: Run** the full `npm test` and `npx tsc --noEmit` — expect PASS (existing prompts/validate tests may need the example phrases to stay clean; they already are).
- [ ] **Step 5: Commit** `git commit -m "Treat weak phrases as soft problems that trigger one repair"`.

### Task 3: Scene-aware prompts and paragraph endpoint

**Files:**
- Modify: `server/src/prompts.ts` (`EXAMPLE_LESSON`, `lessonSystemPrompt`, `PARAGRAPH_SYSTEM_PROMPT`, `paragraphUserMessage`)
- Modify: `server/src/schema.ts` (`ParagraphRequestSchema`)
- Modify: `server/src/service.ts` (`createParagraph`, `paragraphOptions`, salvage call), `server/src/app.ts` (pass `scene`)
- Test: `server/test/prompts.test.ts`, `server/test/app.test.ts`

**Interfaces:**
- Produces: `paragraphUserMessage(objects: {word; focusPhrase}[], scene?: Scene): ChatMessage` (includes the scene text when given); `ParagraphRequestSchema` accepts `scene?: { english: string (max 80); vietnamese: string (max 80) }`; `createParagraph` args accept `scene?: Scene`; the lesson salvage passes `draft.scene`.
- Consumes: `Scene` from Task 1.

- [ ] **Step 1: Write failing tests** in `prompts.test.ts`: the lesson prompt asks for `"scene"` first and says phrases are what people usually say or do in that scene with objects that are visible; the example lesson has a `scene` and still passes the existing quality checks; the old sentence "may describe a way to use the object" is gone; `paragraphUserMessage(objects, scene)` contains the scene english text and `paragraphUserMessage(objects)` does not contain `"scene"`. In `app.test.ts`: `/v1/lessons/paragraph` returns 200 with and without `scene` in the body, and a body with a 200-char scene returns 400.
- [ ] **Step 2: Run** `npx vitest run test/prompts.test.ts test/app.test.ts` — expect FAIL.
- [ ] **Step 3: Implement.** Prompt wording is yours; it must cover: name the scene first (short noun phrase, with Vietnamese); meanings fit the scene; both phrases are chunks people really say or do in this scene, only for visible objects; natural Vietnamese; paragraph tells one realistic situation of the scene without guesses (jobs, intentions); keep every existing rule (verbatim focus phrases, JSON only, unlike-the-photo example note). Plumb `scene` through the paragraph request, service and salvage.
- [ ] **Step 4: Run** full `npm test` and `npx tsc --noEmit` — expect PASS.
- [ ] **Step 5: Commit** `git commit -m "Make lesson content follow the scene of the photo"`.

### Task 4: Check on real photos and document

**Files:**
- Modify: `server/README.md` (document the `scene` field and the optional `scene` in the paragraph request)

- [ ] **Step 1:** Ask the user for 3 to 4 photos (the server does not keep images). Start `npm run dev`, post each photo to the lesson endpoint (use the existing test page `server/src/test-page.ts` or curl), and record scene, phrases and paragraph.
- [ ] **Step 2:** Compare with what the previous prompt produced (`git stash` or the `cde20a0` prompt) on the same photos. Report to the user: phrases that fit the scene, remaining weak phrases, repair count (`repairs` in the `requests` table), latency. Do not claim improvement without this comparison.
- [ ] **Step 3:** Update `server/README.md`, then run `npm test`, `npx tsc --noEmit`.
- [ ] **Step 4: Commit** `git commit -m "Document the scene field"`.
