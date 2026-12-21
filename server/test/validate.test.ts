import { describe, expect, it } from 'vitest';

import type { ModelLesson } from '../src/schema.js';
import {
  QUALITY_PROBLEM,
  lessonProblems,
  normalize,
  paragraphProblems,
  phraseIssues,
  pointToBox,
  slugify,
  toFractionPoint,
} from '../src/validate.js';
import { sampleModelLesson } from './helpers.js';

const clone = (): ModelLesson => structuredClone(sampleModelLesson);

describe('normalize and lessonProblems', () => {
  it('accepts the sample lesson and derives stable ids', () => {
    const lesson = normalize(sampleModelLesson, 5);
    expect(lessonProblems(lesson, 5)).toEqual([]);
    expect(lesson.objects.map((o) => o.id)).toEqual(['desk', 'laptop', 'cup']);
    expect(lesson.objects[0]?.phrases.map((p) => p.id)).toEqual([
      'at-my-desk',
      'work-at-a-desk',
    ]);
  });

  it('makes duplicate and empty ids unique', () => {
    const model = clone();
    model.objects[1]!.word = 'Desk';
    model.objects[2]!.word = '???';
    const lesson = normalize(model, 5);
    expect(lesson.objects.map((o) => o.id)).toEqual(['desk', 'desk-2', 'object-3']);
  });

  it('keeps at most maxObjects objects', () => {
    const lesson = normalize(sampleModelLesson, 2);
    expect(lesson.objects).toHaveLength(2);
  });

  it('forgives a tiny point overflow but not a clearly wrong point', () => {
    const model = clone();
    model.objects[0]!.point = { x: 1020, y: -30 };
    const fixed = normalize(model, 5).objects[0]!.point;
    expect(fixed).toEqual({ x: 1, y: 0 });
    expect(lessonProblems(normalize(model, 5), 5)).toEqual([]);

    model.objects[0]!.point = { x: 1400, y: 500 };
    const problems = lessonProblems(normalize(model, 5), 5);
    expect(problems.join('\n')).toContain('point of "desk"');
  });

  it('reads a 0..1000 answer as fractions and leaves fractions alone', () => {
    expect(toFractionPoint({ x: 344, y: 403 })).toEqual({ x: 0.344, y: 0.403 });
    expect(toFractionPoint({ x: 0.5, y: 0.75 })).toEqual({ x: 0.5, y: 0.75 });
    expect(toFractionPoint({ x: 1000, y: 0 })).toEqual({ x: 1, y: 0 });
    expect(toFractionPoint({ x: 5, y: 700 })).toEqual({ x: 0.005, y: 0.7 });
    const model = clone();
    model.objects[0]!.point = { x: 478, y: 848 };
    expect(normalize(model, 5).objects[0]!.point).toEqual({ x: 0.478, y: 0.848 });
    expect(lessonProblems(normalize(model, 5), 5)).toEqual([]);
  });

  it('flags two objects pointing at the same spot', () => {
    const model = clone();
    model.objects[1]!.point = { x: model.objects[0]!.point.x + 20, y: model.objects[0]!.point.y };
    const problems = lessonProblems(normalize(model, 5), 5);
    expect(problems.join('\n')).toContain('"desk" and "laptop" point at the same spot');
  });

  it('keeps a derived box inside the image for apps that still draw boxes', () => {
    for (const point of [
      { x: 0, y: 0 },
      { x: 1, y: 1 },
      { x: 0.5, y: 0.5 },
      { x: 0.99, y: 0.01 },
    ]) {
      const box = pointToBox(point);
      expect(box.left).toBeGreaterThanOrEqual(0);
      expect(box.top).toBeGreaterThanOrEqual(0);
      expect(box.left + box.width).toBeLessThanOrEqual(1.0001);
      expect(box.top + box.height).toBeLessThanOrEqual(1.0001);
    }
    const mid = pointToBox({ x: 0.5, y: 0.5 });
    expect(mid.left + mid.width / 2).toBeCloseTo(0.5);
    expect(mid.top + mid.height / 2).toBeCloseTo(0.5);
  });

  it('reports a missing focus phrase in the paragraph', () => {
    const model = clone();
    model.paragraph.sentences = model.paragraph.sentences.slice(0, 1);
    const problems = lessonProblems(normalize(model, 5), 5);
    expect(problems.join('\n')).toContain('"use my laptop"');
    expect(problems.join('\n')).toContain('"a cup of tea"');
  });

  it('reports bad phrase counts, missing focus and empty fields', () => {
    const model = clone();
    model.objects[0]!.phrases = [];
    model.objects[2]!.wordIpa = '  ';
    const lesson = normalize(model, 5);
    // normalize repairs a missing focus flag, so remove it after the fact.
    lesson.objects[1]!.phrases = lesson.objects[1]!.phrases.map((p) => ({ ...p, focus: false }));
    const text = lessonProblems(lesson, 5).join('\n');
    expect(text).toContain('1 or 2 phrases');
    expect(text).toContain('needs one focus phrase');
    expect(text).toContain('needs word, wordMeaning and wordIpa');
  });

  it('picks exactly one focus phrase when the model flags none or several', () => {
    const none = clone();
    none.objects[0]!.phrases.forEach((p) => (p.focus = false));
    // The paragraph says "use my laptop"; only the laptop object's phrases appear in it.
    none.objects[1]!.phrases.forEach((p) => (p.focus = false));
    none.objects[1]!.phrases[1]!.english = 'use my laptop';
    none.objects[1]!.phrases[0]!.english = 'open my laptop';
    const fixedNone = normalize(none, 5);
    for (const o of fixedNone.objects) expect(o.phrases.filter((p) => p.focus)).toHaveLength(1);
    expect(fixedNone.objects[1]!.phrases.find((p) => p.focus)!.english).toBe('use my laptop');
    expect(fixedNone.objects[0]!.phrases[0]!.focus).toBe(true);

    const many = clone();
    many.objects[2]!.phrases.forEach((p) => (p.focus = true));
    const fixedMany = normalize(many, 5);
    expect(fixedMany.objects[2]!.phrases.filter((p) => p.focus)).toHaveLength(1);
    expect(fixedMany.objects[2]!.phrases.find((p) => p.focus)!.english).toBe('a cup of tea');
  });

  it('is case-insensitive when looking for focus phrases', () => {
    const model = clone();
    model.paragraph.sentences[0]!.english = 'I sit AT MY DESK in the morning.';
    expect(lessonProblems(normalize(model, 5), 5)).toEqual([]);
  });
});

describe('paragraphProblems', () => {
  it('needs 1 to 6 complete sentences containing every focus phrase', () => {
    const sentences = sampleModelLesson.paragraph.sentences;
    expect(paragraphProblems(sentences, ['at my desk'])).toEqual([]);
    expect(paragraphProblems([], []).join()).toContain('between 1 and 6');
    expect(
      paragraphProblems([{ english: 'Hi.', vietnamese: '', ipa: '/haɪ/' }], []).join(),
    ).toContain('needs english, vietnamese and ipa');
    expect(paragraphProblems(sentences, ['a pot of coffee']).join()).toContain(
      'a pot of coffee',
    );
  });
});

describe('slugify', () => {
  it('produces ids the app accepts', () => {
    expect(slugify('A cup of Tea!')).toBe('a-cup-of-tea');
    expect(slugify('  --hello  world-- ')).toBe('hello-world');
    expect(slugify('ở bàn')).toBe('b-n');
    expect(slugify('x'.repeat(100))).toHaveLength(64);
  });
});

describe('scene', () => {
  it('normalize keeps a trimmed scene', () => {
    const model = clone();
    model.scene = { english: ' a home workspace ', vietnamese: ' Góc làm việc tại nhà ' };
    expect(normalize(model, 5).scene).toEqual({
      english: 'a home workspace',
      vietnamese: 'Góc làm việc tại nhà',
    });
  });

  it('normalize omits scene when missing or blank', () => {
    expect('scene' in normalize(clone(), 5)).toBe(false);
    const model = clone();
    model.scene = { english: ' ', vietnamese: '' };
    expect('scene' in normalize(model, 5)).toBe(false);
  });
});

describe('weak phrases', () => {
  it('phraseIssues flags a place + adjective + noun scene phrase', () => {
    expect(phraseIssues('in a black shirt', 'shirt')).toEqual(['place-adjective']);
    expect(phraseIssues('on the laptop', 'laptop')).toEqual(['bare-place']);
    for (const ok of ['at the table', 'by the window', 'put on a shirt']) {
      expect(phraseIssues(ok, ok.split(' ').pop()!), ok).toEqual([]);
    }
  });

  it('lessonProblems reports weak phrases as quality problems', () => {
    const model = clone();
    model.objects[1]!.phrases[1]!.english = 'on the laptop';
    const problems = lessonProblems(normalize(model, 5), 5);
    expect(problems).toHaveLength(1);
    expect(problems[0]).toMatch(new RegExp(`^${QUALITY_PROBLEM}`));
    expect(problems[0]).toContain('on the laptop');
  });
});
