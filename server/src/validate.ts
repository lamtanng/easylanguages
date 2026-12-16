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

function clampBox(box: LessonObject['box']): LessonObject['box'] {
  // Only forgive tiny overflows; a box that is clearly outside the photo is
  // reported instead of being silently moved onto the wrong spot.
  const slack = 0.05;
  let { left, top, width, height } = box;
  if (left < 0 && left >= -slack) left = 0;
  if (top < 0 && top >= -slack) top = 0;
  if (left + width > 1 && left + width <= 1 + slack) width = 1 - left;
  if (top + height > 1 && top + height <= 1 + slack) height = 1 - top;
  return { left, top, width, height };
}

const clean = (s: string): string => s.trim().replace(/\s+/g, ' ');

/** Turns the model's answer into the contract shape with stable ids. */
export function normalize(model: ModelLesson, maxObjects: number): LessonContent {
  const objectIds = new Set<string>();
  const phraseIds = new Set<string>();
  const objects = model.objects.slice(0, maxObjects).map((o, i): LessonObject => {
    const word = clean(o.word);
    return {
      id: uniqueId(slugify(word), `object-${i + 1}`, objectIds),
      word,
      wordMeaning: clean(o.wordMeaning),
      wordIpa: clean(o.wordIpa),
      box: clampBox(o.box),
      phrases: o.phrases.map((p, j) => {
        const english = clean(p.english);
        return {
          id: uniqueId(slugify(english), `phrase-${i + 1}-${j + 1}`, phraseIds),
          english,
          meaning: clean(p.meaning),
          ipa: clean(p.ipa),
          focus: p.focus,
        };
      }),
    };
  });
  return { objects, paragraph: { sentences: normalizeSentences(model.paragraph) } };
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
  const focus: string[] = [];
  for (const o of objects) {
    if (objectIds.has(o.id)) problems.push(`Object "${o.id}" is duplicated.`);
    objectIds.add(o.id);
    if (!o.word || !o.wordMeaning || !o.wordIpa) {
      problems.push(`Object "${o.id}" needs word, wordMeaning and wordIpa.`);
    }
    const b = o.box;
    const inside =
      b.left >= 0 &&
      b.top >= 0 &&
      b.width > 0 &&
      b.height > 0 &&
      b.left + b.width <= 1.0001 &&
      b.top + b.height <= 1.0001;
    if (!inside) {
      problems.push(
        `The box of "${o.id}" must be fractions of the image inside 0..1 ` +
          '(left, top, width, height measured from the top-left corner).',
      );
    }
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
    }
  }
  problems.push(...paragraphProblems(lesson.paragraph.sentences, focus));
  return problems;
}
