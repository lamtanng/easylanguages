import type {
  LessonContent,
  LessonObject,
  ModelLesson,
  ModelParagraph,
  Sentence,
} from './schema.js';

const ID_PATTERN = /^[a-z0-9-]{1,64}$/;

export function slugify(text: string): string {
  const slug = text
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
  return slug.slice(0, 64).replace(/-+$/g, '');
}

function uniqueId(base: string, fallback: string, used: Set<string>): string {
  const root = base || fallback;
  let id = root;
  for (let n = 2; used.has(id); n++) {
    const suffix = `-${n}`;
    id = root.slice(0, 64 - suffix.length) + suffix;
  }
  used.add(id);
  return id;
}

/**
 * The prompt asks for integers 0..1000 (the native scale of Gemini, which
 * ignores a request for fractions when it thinks little). Left to their own
 * habits models also answer in fractions or percent, so the scale is always
 * stated in the prompt. An answer that is clearly fractions (both values at
 * most 1 and not whole numbers) is still accepted as fractions.
 */
export function toFractionPoint(point: { x: number; y: number }): { x: number; y: number } {
  const fractions =
    point.x <= 1 && point.y <= 1 && !(Number.isInteger(point.x) && Number.isInteger(point.y));
  const per = fractions ? 1 : 1000;
  return { x: point.x / per, y: point.y / per };
}

/** Only forgive tiny overflows; a point clearly outside the photo is reported. */
function clampPoint(point: LessonObject['point']): LessonObject['point'] {
  const slack = 0.05;
  const fix = (n: number) => (n < 0 && n >= -slack ? 0 : n > 1 && n <= 1 + slack ? 1 : n);
  return { x: fix(point.x), y: fix(point.y) };
}

/** Side of the square drawn around a point for apps that still show boxes. */
export const POINT_BOX_SIZE = 0.16;

/** A small square centred on the point, moved inward so it stays inside the image. */
export function pointToBox(point: LessonObject['point']): LessonObject['box'] {
  const size = POINT_BOX_SIZE;
  const round = (n: number) => Math.round(n * 10_000) / 10_000;
  const inside = (n: number) => round(Math.min(Math.max(n - size / 2, 0), 1 - size));
  return { left: inside(point.x), top: inside(point.y), width: size, height: size };
}

/** Two objects pointed at (almost) the same spot means one of them is wrong. */
const MIN_POINT_DISTANCE = 0.05;

/**
 * An article, a describing word and a noun ("a big bag"): no verb, no
 * preposition, so it teaches little. Prompts steer away from these; this is how
 * tests and the model comparison count them.
 */
const ADJECTIVES =
  'big|small|large|little|new|old|nice|beautiful|good|great|tall|long|wide|short|heavy|light|green|red|blue|black|white|yellow|brown|grey|gray|wooden|round|soft|hard|clean|dirty|empty|full|pretty|cute|lovely|tiny|huge';
const FILLER_PHRASE = new RegExp(`^(a|an|the|my) (${ADJECTIVES}) [a-z]+$`, 'i');

export function isFillerPhrase(phrase: string): boolean {
  return FILLER_PHRASE.test(phrase.trim());
}

const PLACES =
  'on|in|near|by|under|at|next to|behind|in front of|beside|above|below|inside|outside|against';
/** "a book on the table": a noun placed somewhere. True but trivial, and boring when every phrase has this shape. */
const FORMULAIC_PLACE = new RegExp(`^(a|an|the|my) [a-z]+ (${PLACES}) (the|a|an|my) [a-z]+$`, 'i');

export type PhraseIssue =
  | 'filler'
  | 'formulaic'
  | 'bare-place'
  | 'place-adjective'
  | 'off-topic'
  | 'length';

/** A preposition and a noun with nothing else: "behind the tree", "inside the bag". */
const BARE_PLACE = new RegExp(`^(${PLACES}) (the|a|an|my) [a-z]+$`, 'i');
/** A preposition, an article, a describing word and a noun ("in a black shirt"): a scene description. */
const PLACE_ADJECTIVE = new RegExp(`^(${PLACES}) (the|a|an|my) (${ADJECTIVES}) [a-z]+$`, 'i');
/** Fixed expressions that are worth learning as they are. */
const FIXED_PLACE =
  /^(at|in|by|on) (the|a|my) (table|desk|window|door|kitchen|park|garden|corner|bed|office|station|shop|floor|wall|street|bus|train)$/i;

/**
 * Quality problems of one phrase for an object. Not validation: these only
 * count how often a model writes weak phrases, so prompts can be tuned.
 *  - filler: adjective + noun ("a big bag")
 *  - formulaic: the noun-on-the-place shape ("a book on the table")
 *  - bare-place: preposition + noun ("behind the tree") unless a fixed expression ("at the table")
 *  - place-adjective: preposition + adjective + noun ("in a black shirt")
 *  - off-topic: the phrase does not contain the object's word
 *  - length: fewer than 2 or more than 5 words
 */
export function phraseIssues(phrase: string, word: string): PhraseIssue[] {
  const text = phrase.trim().toLowerCase();
  const issues: PhraseIssue[] = [];
  if (isFillerPhrase(text)) issues.push('filler');
  if (FORMULAIC_PLACE.test(text)) issues.push('formulaic');
  if (BARE_PLACE.test(text) && !FIXED_PLACE.test(text)) issues.push('bare-place');
  if (PLACE_ADJECTIVE.test(text)) issues.push('place-adjective');
  const w = word.trim().toLowerCase().replace(/[.*+?^${}()|[\]\\]/g, (c) => '\\' + c);
  const stem = w.endsWith('y') ? `(${w}|${w.slice(0, -1)}ies)` : `${w}(s|es)?`;
  if (!new RegExp(`\\b${stem}\\b`).test(text)) issues.push('off-topic');
  const words = text.split(/\s+/).length;
  if (words < 2 || words > 5) issues.push('length');
  return issues;
}

const clean = (s: string): string => s.trim().replace(/\s+/g, ' ');

/** Turns the model's answer into the contract shape with stable ids. */
export function normalize(model: ModelLesson, maxObjects: number): LessonContent {
  const objectIds = new Set<string>();
  const phraseIds = new Set<string>();
  const sentences = normalizeSentences(model.paragraph);
  const text = paragraphText(sentences);
  const objects = model.objects.slice(0, maxObjects).map((o, i): LessonObject => {
    const word = clean(o.word);
    const point = clampPoint(toFractionPoint(o.point));
    return {
      id: uniqueId(slugify(word), `object-${i + 1}`, objectIds),
      word,
      wordMeaning: clean(o.wordMeaning),
      wordIpa: clean(o.wordIpa),
      point,
      box: pointToBox(point),
      phrases: withOneFocus(
        o.phrases.map((p, j) => {
          const english = clean(p.english);
          return {
            id: uniqueId(slugify(english), `phrase-${i + 1}-${j + 1}`, phraseIds),
            english,
            meaning: clean(p.meaning),
            ipa: clean(p.ipa),
            focus: p.focus,
          };
        }),
        text,
      ),
    };
  });
  const scene = model.scene
    ? { english: clean(model.scene.english), vietnamese: clean(model.scene.vietnamese) }
    : undefined;
  return {
    ...(scene && scene.english && scene.vietnamese ? { scene } : {}),
    objects,
    paragraph: { sentences },
  };
}

/**
 * Exactly one focus phrase per object. Models sometimes flag none or several.
 * Pick the flagged phrase that really appears in the paragraph, else the first
 * flagged one; with none flagged, the first phrase that appears in the
 * paragraph, else the first phrase. No wording is invented.
 */
function withOneFocus<T extends { english: string; focus: boolean }>(
  phrases: T[],
  paragraph: string,
): T[] {
  if (phrases.length === 0) return phrases;
  const inText = (p: T) => paragraph.includes(p.english.toLowerCase());
  const flagged = phrases.filter((p) => p.focus);
  const pool = flagged.length > 0 ? flagged : phrases;
  const chosen = pool.find(inText) ?? pool[0]!;
  return phrases.map((p) => ({ ...p, focus: p === chosen }));
}

/**
 * Models sometimes return the sentences as a bare array instead of
 * { sentences: [...] }. The meaning is unambiguous, so wrap it; anything else
 * is left for the schema to reject.
 */
export function coerceParagraph(value: unknown): unknown {
  return Array.isArray(value) ? { sentences: value } : value;
}

export function coerceLesson(raw: unknown): unknown {
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) return raw;
  const lesson = raw as Record<string, unknown>;
  return 'paragraph' in lesson
    ? { ...lesson, paragraph: coerceParagraph(lesson.paragraph) }
    : raw;
}

export function normalizeSentences(paragraph: ModelParagraph): Sentence[] {
  return paragraph.sentences.map((s) => ({
    english: clean(s.english),
    vietnamese: clean(s.vietnamese),
    ipa: clean(s.ipa),
  }));
}

const paragraphText = (sentences: Sentence[]): string =>
  sentences.map((s) => s.english).join(' ').toLowerCase();

/** Start of the problem raised for a phrase that teaches little. Soft: it asks for a repair but never fails a lesson. */
export const QUALITY_PROBLEM = 'Weak phrase';
const WEAK_ISSUES: PhraseIssue[] = ['filler', 'formulaic', 'bare-place', 'place-adjective'];

/** Start of the problem raised when a paragraph misses a focus phrase. */
export const FOCUS_PHRASE_PROBLEM = 'The paragraph must contain the focus phrase';

/** Checks only the paragraph; also used when a paragraph is regenerated. */
export function paragraphProblems(
  sentences: Sentence[],
  focusPhrases: string[],
): string[] {
  const problems: string[] = [];
  if (sentences.length < 1 || sentences.length > 6) {
    problems.push('The paragraph must have between 1 and 6 sentences.');
  }
  if (sentences.some((s) => !s.english || !s.vietnamese || !s.ipa)) {
    problems.push('Every sentence needs english, vietnamese and ipa.');
  }
  const text = paragraphText(sentences);
  for (const phrase of focusPhrases) {
    if (!text.includes(phrase.toLowerCase())) {
      problems.push(
        `${FOCUS_PHRASE_PROBLEM} "${phrase}" exactly as written.`,
      );
    }
  }
  return problems;
}

/**
 * Mirrors the app's validateLesson (lib/domain/lesson.dart). A valid shape
 * does not prove the English, Vietnamese or IPA is correct.
 */
export function lessonProblems(
  lesson: LessonContent,
  maxObjects: number,
): string[] {
  const problems: string[] = [];
  const { objects } = lesson;
  if (objects.length === 0) problems.push('There are no objects.');
  if (objects.length > maxObjects) {
    problems.push(`There are more than ${maxObjects} objects.`);
  }
  const phraseIds = new Set<string>();
  const objectIds = new Set<string>();
  const seenPoints: { id: string; point: LessonObject['point'] }[] = [];
  const focus: string[] = [];
  for (const o of objects) {
    if (objectIds.has(o.id)) problems.push(`Object "${o.id}" is duplicated.`);
    objectIds.add(o.id);
    if (!o.word || !o.wordMeaning || !o.wordIpa) {
      problems.push(`Object "${o.id}" needs word, wordMeaning and wordIpa.`);
    }
    const p = o.point;
    const inside = Number.isFinite(p.x) && Number.isFinite(p.y) && p.x >= 0 && p.x <= 1 && p.y >= 0 && p.y <= 1;
    if (!inside) {
      problems.push(
        `The point of "${o.id}" must be fractions of the image inside 0..1 ` +
          '(x from the left edge, y from the top edge).',
      );
    }
    for (const other of seenPoints) {
      if (Math.hypot(p.x - other.point.x, p.y - other.point.y) < MIN_POINT_DISTANCE) {
        problems.push(
          `Objects "${other.id}" and "${o.id}" point at the same spot; each point must be on its own object.`,
        );
      }
    }
    seenPoints.push({ id: o.id, point: p });
    if (o.phrases.length < 1 || o.phrases.length > 2) {
      problems.push(`Object "${o.id}" must have 1 or 2 phrases.`);
    }
    if (!o.phrases.some((p) => p.focus)) {
      problems.push(`Object "${o.id}" needs one focus phrase.`);
    }
    for (const p of o.phrases) {
      if (!ID_PATTERN.test(p.id)) problems.push(`Phrase id "${p.id}" is invalid.`);
      if (phraseIds.has(p.id)) problems.push(`Phrase "${p.id}" is duplicated.`);
      phraseIds.add(p.id);
      if (!p.english || !p.meaning || !p.ipa) {
        problems.push(`Phrase "${p.id}" needs english, meaning and ipa.`);
      }
      if (p.focus) focus.push(p.english);
      const weak = phraseIssues(p.english, o.word).filter((i) => WEAK_ISSUES.includes(i));
      if (weak.length > 0) {
        problems.push(
          `${QUALITY_PROBLEM} "${p.english}" (${weak.join(', ')}): use a verb phrase people really say with the ${o.word}, not a place or a description.`,
        );
      }
    }
  }
  problems.push(...paragraphProblems(lesson.paragraph.sentences, focus));
  return problems;
}
