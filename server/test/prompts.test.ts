import { describe, expect, it } from 'vitest';
import {
  EXAMPLE_LESSON,
  EXAMPLE_PARAGRAPH_INPUT,
  PARAGRAPH_SYSTEM_PROMPT,
  lessonSystemPrompt,
} from '../src/prompts.js';
import { ModelLessonSchema } from '../src/schema.js';
import { lessonProblems, normalize, paragraphProblems } from '../src/validate.js';

describe('prompt examples', () => {
  it('the example lesson passes the same checks as a real answer', () => {
    const parsed = ModelLessonSchema.parse(EXAMPLE_LESSON);
    expect(lessonProblems(normalize(parsed, 5), 5)).toEqual([]);
  });

  it('the example paragraph contains every example focus phrase verbatim', () => {
    const focus = EXAMPLE_PARAGRAPH_INPUT.map((o) => o.focusPhrase);
    expect(focus).toEqual(['turn on the lamp', 'sit on the sofa', 'water the plant']);
    expect(paragraphProblems(EXAMPLE_LESSON.paragraph.sentences, focus)).toEqual([]);
  });

  it('both prompts carry their example and the do-not-copy warning', () => {
    const lesson = lessonSystemPrompt(5);
    expect(lesson).toContain(JSON.stringify(EXAMPLE_LESSON));
    expect(lesson).toContain('never copy them');
    expect(PARAGRAPH_SYSTEM_PROMPT).toContain(JSON.stringify(EXAMPLE_LESSON.paragraph));
    expect(PARAGRAPH_SYSTEM_PROMPT).toContain(JSON.stringify(EXAMPLE_PARAGRAPH_INPUT));
  });

  it('the example objects are not the ones in the usual test photos', () => {
    const words = EXAMPLE_LESSON.objects.map((o) => o.word);
    expect(words).not.toContain('desk');
    expect(words).not.toContain('laptop');
    expect(words).not.toContain('cup');
  });
});
