import { describe, expect, it } from 'vitest';
import {
  EXAMPLE_LESSON,
  EXAMPLE_PARAGRAPH_INPUT,
  PARAGRAPH_SYSTEM_PROMPT,
  lessonSystemPrompt,
  paragraphUserMessage,
} from '../src/prompts.js';
import { ModelLessonSchema } from '../src/schema.js';
import { isFillerPhrase, lessonProblems, normalize, paragraphProblems, phraseIssues } from '../src/validate.js';

describe('prompt examples', () => {
  it('the example lesson passes the same checks as a real answer', () => {
    const parsed = ModelLessonSchema.parse(EXAMPLE_LESSON);
    expect(parsed.objects).toHaveLength(6);
    expect(lessonProblems(normalize(parsed, 8), 8)).toEqual([]);
  });

  it('the example paragraph contains every example focus phrase verbatim', () => {
    const focus = EXAMPLE_PARAGRAPH_INPUT.map((o) => o.focusPhrase);
    expect(focus).toEqual([
      'turn on the lamp',
      'sit on the sofa',
      'water the plant',
      'lie on the rug',
      'open the window',
      'check the clock',
    ]);
    expect(paragraphProblems(EXAMPLE_LESSON.paragraph.sentences, focus)).toEqual([]);
  });

  it('both prompts carry their example and the do-not-copy warning', () => {
    const lesson = lessonSystemPrompt(5);
    expect(lesson).toContain(JSON.stringify(EXAMPLE_LESSON));
    expect(lesson).toContain('never copy them');
    expect(PARAGRAPH_SYSTEM_PROMPT).toContain(JSON.stringify(EXAMPLE_LESSON.paragraph));
    expect(PARAGRAPH_SYSTEM_PROMPT).toContain(JSON.stringify(EXAMPLE_PARAGRAPH_INPUT));
  });

  it('asks for 5 to 8 objects and a paragraph long enough to hold their phrases', () => {
    const prompt = lessonSystemPrompt(8);
    expect(prompt).toContain('Choose 5 to 8 clear');
    expect(prompt).toContain('4-6 short sentences');
    expect(prompt).toContain('never more than 6 sentences');
    // A smaller cap never asks for more objects than it allows.
    expect(lessonSystemPrompt(3)).toContain('Choose 3 to 3 clear');
    expect(PARAGRAPH_SYSTEM_PROMPT).toContain('3-6 short sentences');
  });

  it('the example does not teach filler phrases (adjective + noun)', () => {
    for (const o of EXAMPLE_LESSON.objects) {
      for (const p of o.phrases) {
        expect(isFillerPhrase(p.english), p.english).toBe(false);
      }
    }
  });

  it('the example phrases pass the phrase quality checks, with varied second phrases', () => {
    for (const o of EXAMPLE_LESSON.objects) {
      for (const p of o.phrases) {
        expect(phraseIssues(p.english, o.word), p.english).toEqual([]);
      }
    }
    // Not the same scene-description shape over and over: the second phrases differ in their first word.
    const firstWords = EXAMPLE_LESSON.objects.map((o) => o.phrases.find((p) => !p.focus)!.english.split(' ')[0]);
    expect(new Set(firstWords).size).toBeGreaterThanOrEqual(4);
  });

  it('flags weak phrases: filler, scene descriptions, off-topic and wrong length', () => {
    expect(phraseIssues('a big bag', 'bag')).toEqual(['filler']);
    expect(phraseIssues('a book on the table', 'book')).toEqual(['formulaic']);
    expect(phraseIssues('wear a helmet', 'bag')).toEqual(['off-topic']);
    expect(phraseIssues('behind the tree', 'tree')).toEqual(['bare-place']);
    expect(phraseIssues('inside the bag', 'bag')).toEqual(['bare-place']);
    // Fixed expressions are fine as they are.
    expect(phraseIssues('at the table', 'table')).toEqual([]);
    expect(phraseIssues('in the park', 'park')).toEqual([]);
    expect(phraseIssues('bag', 'bag')).toEqual(['length']);
    expect(phraseIssues('put a very small bag on the floor', 'bag')).toEqual(['length']);
    // Plurals and -y words count as the object word.
    expect(phraseIssues('a pair of shoes', 'shoe')).toEqual([]);
    expect(phraseIssues('visit the nearest bakeries', 'bakery')).toEqual([]);
    for (const good of ['use my laptop', 'at the table', 'take care of the plant', 'roll up the rug']) {
      expect(phraseIssues(good, good.split(' ').pop()!), good).toEqual([]);
    }
  });

  it('recognises filler phrases and leaves real collocations alone', () => {
    for (const filler of ['a big bag', 'a new laptop', 'the green plant', 'my heavy backpack', 'An old stool']) {
      expect(isFillerPhrase(filler), filler).toBe(true);
    }
    for (const good of ['use my laptop', 'a cup of tea', 'at the table', 'a lamp on the desk', 'wear a helmet', 'buy a sofa', 'a plant in a pot']) {
      expect(isFillerPhrase(good), good).toBe(false);
    }
  });

  it('tells the model what a good phrase and a good count look like', () => {
    const prompt = lessonSystemPrompt(8);
    expect(prompt).toContain('DIFFERENT patterns');
    expect(prompt).toContain('Never invent a collocation');
    expect(prompt).toContain('Never write a scene description');
    expect(prompt).toContain('never an adjective + noun');
    expect(prompt).toContain('concrete everyday action');
    expect(prompt).toContain('about 7 on a busy photo');
    expect(prompt).toContain('real diary entry');
  });

  it('the example objects are not the ones in the usual test photos', () => {
    const words = EXAMPLE_LESSON.objects.map((o) => o.word);
    expect(words).not.toContain('desk');
    expect(words).not.toContain('laptop');
    expect(words).not.toContain('cup');
  });
});

describe('scene-aware prompts', () => {
  it('asks for the scene first and for phrases people use in that scene', () => {
    const prompt = lessonSystemPrompt(8);
    expect(prompt).toContain('"scene"');
    expect(prompt).toContain('usually say or do in this scene');
    expect(prompt).toContain('visible');
    expect(prompt).not.toContain('may describe a way to use the object');
    expect(EXAMPLE_LESSON.scene?.english).toBeTruthy();
    expect(EXAMPLE_LESSON.scene?.vietnamese).toBeTruthy();
  });

  it('puts the scene in the paragraph request only when there is one', () => {
    const objects = [{ word: 'desk', focusPhrase: 'work at a desk' }];
    const withScene = paragraphUserMessage(objects, { english: 'a home workspace', vietnamese: 'Góc làm việc' });
    expect(JSON.stringify(withScene)).toContain('a home workspace');
    expect(JSON.stringify(paragraphUserMessage(objects))).not.toContain('scene');
  });
});

describe('stricter prompt rules', () => {
  it('asks for a verb to start every phrase and forbids people and relationships in the paragraph', () => {
    const lesson = lessonSystemPrompt(8);
    expect(lesson).toContain('Every phrase starts with a verb');
    expect(lesson).toContain('Never mention other people or family relationships');
    expect(PARAGRAPH_SYSTEM_PROMPT).toContain('Never mention other people or family relationships');
  });
});
