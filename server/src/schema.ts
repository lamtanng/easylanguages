import { z } from 'zod';

const text = z.string();

// What the model is asked to produce. It never invents ids; the server
// derives stable ids from the English text (see normalize in validate.ts).
export const ModelLessonSchema = z.object({
  objects: z.array(
    z.object({
      word: text,
      wordMeaning: text,
      wordIpa: text,
      box: z.object({
        left: z.number(),
        top: z.number(),
        width: z.number(),
        height: z.number(),
      }),
      phrases: z.array(
        z.object({
          english: text,
          meaning: text,
          ipa: text,
          focus: z.boolean(),
        }),
      ),
    }),
  ),
  paragraph: z.object({
    sentences: z.array(
      z.object({ english: text, vietnamese: text, ipa: text }),
    ),
  }),
});
export type ModelLesson = z.infer<typeof ModelLessonSchema>;

export const ModelParagraphSchema = ModelLessonSchema.shape.paragraph;
export type ModelParagraph = z.infer<typeof ModelParagraphSchema>;

// The response contract with the app: same shape as the app's Lesson model
// (normalised boxes, two phrases per object, one focus phrase per object),
// plus stable ids. Photo, createdAt and selection are client-side concerns.
export interface Box {
  left: number;
  top: number;
  width: number;
  height: number;
}
export interface LessonPhrase {
  id: string;
  english: string;
  meaning: string;
  ipa: string;
  focus: boolean;
}
export interface LessonObject {
  id: string;
  word: string;
  wordMeaning: string;
  wordIpa: string;
  box: Box;
  phrases: LessonPhrase[];
}
export interface Sentence {
  english: string;
  vietnamese: string;
  ipa: string;
}
export interface LessonContent {
  objects: LessonObject[];
  paragraph: { sentences: Sentence[] };
}

export const ParagraphRequestSchema = z.object({
  requestId: z.string().regex(/^[A-Za-z0-9_-]{8,64}$/),
  objects: z
    .array(
      z.object({
        word: z.string().min(1).max(60),
        focusPhrase: z.string().min(1).max(80),
      }),
    )
    .min(1)
    .max(5),
});

export const modelLessonJsonSchema = z.toJSONSchema(ModelLessonSchema);
export const modelParagraphJsonSchema = z.toJSONSchema(ModelParagraphSchema);
