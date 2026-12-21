import { z } from 'zod';

const text = z.string();

// What the model is asked to produce. It never invents ids; the server
// derives stable ids from the English text (see normalize in validate.ts).
export const ModelLessonSchema = z.object({
  // What the photo shows as a whole ("a home workspace"). Optional so an
  // answer without it still parses.
  scene: z.object({ english: text, vietnamese: text }).optional(),
  objects: z.array(
    z.object({
      word: text,
      wordMeaning: text,
      wordIpa: text,
      // One point on the object, as fractions of the image (not a box:
      // pointing is easier for a model and forgives small errors).
      point: z.object({ x: z.number(), y: z.number() }),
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
/** Where the model says the object is: fractions of the image, top-left origin. */
export interface Point {
  x: number;
  y: number;
}
/** Small square around the point, kept so apps that still draw boxes keep working. */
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
  point: Point;
  /** Derived from point; not a detection. */
  box: Box;
  phrases: LessonPhrase[];
}
export interface Sentence {
  english: string;
  vietnamese: string;
  ipa: string;
}
/** The setting of the photo, in English and Vietnamese. */
export interface Scene {
  english: string;
  vietnamese: string;
}
export interface LessonContent {
  scene?: Scene;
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
  scene: z
    .object({ english: z.string().min(1).max(80), vietnamese: z.string().min(1).max(80) })
    .optional(),
});

export const modelLessonJsonSchema = z.toJSONSchema(ModelLessonSchema);
export const modelParagraphJsonSchema = z.toJSONSchema(ModelParagraphSchema);
