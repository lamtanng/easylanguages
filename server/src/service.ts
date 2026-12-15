import { createHash } from 'node:crypto';

import type { Config } from './config.js';
import { ApiError } from './errors.js';
import type { CleanImage } from './image.js';
import {
  PARAGRAPH_SYSTEM_PROMPT,
  lessonSystemPrompt,
  lessonUserMessage,
  paragraphUserMessage,
  repairMessages,
} from './prompts.js';
import {
  RouterError,
  extractJson,
  type ChatMessage,
  type CompletionResult,
  type RouterClient,
} from './router-client.js';
import {
  ModelLessonSchema,
  ModelParagraphSchema,
  modelLessonJsonSchema,
  modelParagraphJsonSchema,
  type LessonContent,
  type Sentence,
} from './schema.js';
import type { RequestKind, Store, UsageMeta } from './store.js';
import { dayKey, nextReset, type Clock } from './time.js';
import {
  lessonProblems,
  normalize,
  normalizeSentences,
  paragraphProblems,
} from './validate.js';

export interface QuotaInfo {
  limit: number;
  used: number;
  remaining: number;
  resetsAt: string;
  timezone: string;
}

export type Logger = (event: string, fields?: Record<string, unknown>) => void;

export interface ServiceDeps {
  config: Config;
  store: Store;
  router: RouterClient;
  clock: Clock;
  log: Logger;
}

interface Run {
  deadline: number;
  day: string;
  meta: UsageMeta;
}

export class LessonService {
  constructor(private readonly deps: ServiceDeps) {}

  quota(installId: string): QuotaInfo {
    const { config, store, clock } = this.deps;
    const now = clock();
    const used = store.usage(installId, 'lesson', dayKey(now, config.quotaTimezone));
    return {
      limit: config.lessonsPerDay,
      used,
      remaining: Math.max(0, config.lessonsPerDay - used),
      resetsAt: nextReset(now, config.quotaTimezone).toISOString(),
      timezone: config.quotaTimezone,
    };
  }

  async createLesson(args: {
    installId: string;
    requestId: string;
    image: CleanImage;
  }): Promise<{ lesson: LessonContent; quota: QuotaInfo }> {
    const { config } = this.deps;
    const dataUrl = `data:${args.image.mime};base64,${args.image.data.toString('base64')}`;
    const lesson = await this.run<LessonContent>(
      'lesson',
      args,
      config.lessonsPerDay,
      async (run) => {
        const system = lessonSystemPrompt(config.maxObjects);
        const messages: ChatMessage[] = [
          { role: 'system', content: system },
          lessonUserMessage(dataUrl),
        ];
        return this.generate(run, {
          model: config.visionModel,
          system,
          messages,
          schemaName: 'lesson',
          jsonSchema: modelLessonJsonSchema,
          parse: (raw) => {
            const model = ModelLessonSchema.parse(raw);
            if (model.objects.length === 0) {
              throw new ApiError(
                422,
                'no_objects',
                'No clear everyday object was found. Try a sharper, closer photo.',
              );
            }
            const out = normalize(model, config.maxObjects);
            return { value: out, problems: lessonProblems(out, config.maxObjects) };
          },
        });
      },
    );
    return { lesson, quota: this.quota(args.installId) };
  }

  async createParagraph(args: {
    installId: string;
    requestId: string;
    objects: { word: string; focusPhrase: string }[];
  }): Promise<{ paragraph: { sentences: Sentence[] }; quota: QuotaInfo }> {
    const { config } = this.deps;
    const focus = args.objects.map((o) => o.focusPhrase.trim());
    const paragraph = await this.run<{ sentences: Sentence[] }>(
      'paragraph',
      args,
      config.paragraphsPerDay,
      async (run) =>
        this.generate(run, {
          model: config.textModel,
          system: PARAGRAPH_SYSTEM_PROMPT,
          messages: [
            { role: 'system', content: PARAGRAPH_SYSTEM_PROMPT },
            paragraphUserMessage(args.objects),
          ],
          schemaName: 'paragraph',
          jsonSchema: modelParagraphJsonSchema,
          parse: (raw) => {
            const sentences = normalizeSentences(ModelParagraphSchema.parse(raw));
            return {
              value: { sentences },
              problems: paragraphProblems(sentences, focus),
            };
          },
        }),
    );
    return { paragraph, quota: this.quota(args.installId) };
  }

  // ------------------------------------------------------------- internals

  /**
   * Quota, idempotency and bookkeeping around one generation. A replayed
   * request returns the stored answer without using a model or a lesson.
   */
  private async run<T>(
    kind: RequestKind,
    args: { installId: string; requestId: string },
    limit: number,
    work: (run: Run) => Promise<T>,
  ): Promise<T> {
    const { config, store, clock, log } = this.deps;
    const now = clock();
    const day = dayKey(now, config.quotaTimezone);
    const begun = store.begin({
      installId: args.installId,
      requestId: args.requestId,
      kind,
      day,
      limit,
      now,
      resultTtlMs: config.resultTtlMs,
    });
    switch (begun.type) {
      case 'replay':
        log('replay', { kind });
        return JSON.parse(begun.result) as T;
      case 'in_progress':
        throw new ApiError(409, 'in_progress', 'This request is still being processed.');
      case 'quota':
        throw new ApiError(
          429,
          'quota_exceeded',
          'The daily limit for creating lessons was reached.',
          {
            quota: {
              limit,
              used: begun.used,
              remaining: 0,
              resetsAt: nextReset(now, config.quotaTimezone).toISOString(),
              timezone: config.quotaTimezone,
            },
          },
        );
      case 'started':
        break;
    }

    const run: Run = {
      deadline: now.getTime() + config.requestTimeoutMs,
      day,
      meta: { repairs: 0 },
    };
    try {
      const value = await work(run);
      run.meta.latencyMs = clock().getTime() - now.getTime();
      store.finishOk(args.installId, args.requestId, JSON.stringify(value), run.meta);
      log(`${kind}_succeeded`, summary(run.meta));
      return value;
    } catch (error) {
      run.meta.latencyMs = clock().getTime() - now.getTime();
      const code = error instanceof ApiError ? error.code : 'internal';
      store.finishFailed(args.installId, args.requestId, code, run.meta);
      log(`${kind}_failed`, { code, ...summary(run.meta) });
      throw error;
    }
  }

  /** One model call plus at most one text-only repair. */
  private async generate<T>(
    run: Run,
    options: {
      model: string;
      system: string;
      messages: ChatMessage[];
      schemaName: string;
      jsonSchema: object;
      parse: (raw: unknown) => { value: T; problems: string[] };
    },
  ): Promise<T> {
    let messages = options.messages;
    for (let attempt = 0; attempt < 2; attempt++) {
      const answer = await this.callModel(run, {
        model: options.model,
        messages,
        schemaName: options.schemaName,
        schema: options.jsonSchema,
      });
      let raw: unknown;
      let problems: string[];
      try {
        raw = extractJson(answer.text);
        const checked = options.parse(raw);
        if (checked.problems.length === 0) return checked.value;
        problems = checked.problems;
      } catch (error) {
        if (error instanceof ApiError) throw error;
        raw = answer.text;
        problems = [
          'The answer was not a JSON object matching the required schema.',
          ...describeSchemaError(error),
        ];
      }
      if (attempt === 1) {
        this.deps.log('invalid_content', { problemCount: problems.length });
        throw new ApiError(
          422,
          'invalid_content',
          'The generated content did not pass validation. Please try again.',
        );
      }
      run.meta.repairs = (run.meta.repairs ?? 0) + 1;
      messages = repairMessages(options.system, raw, problems);
    }
    throw new ApiError(422, 'invalid_content', 'The generated content was not valid.');
  }

  private async callModel(
    run: Run,
    request: {
      model: string;
      messages: ChatMessage[];
      schemaName: string;
      schema: object;
    },
  ): Promise<CompletionResult> {
    const { config, store, clock, router } = this.deps;
    if (!store.reserveGlobalCall(run.day, config.dailyGlobalLimit)) {
      throw new ApiError(
        503,
        'service_busy',
        'The service has reached its daily capacity. Please try again tomorrow.',
      );
    }
    const remaining = run.deadline - clock().getTime();
    if (remaining <= 0) {
      throw new ApiError(504, 'timeout', 'Creating the lesson took too long.');
    }
    try {
      const result = await router.complete({
        ...request,
        signal: AbortSignal.timeout(remaining),
      });
      run.meta.model = result.model ?? run.meta.model;
      run.meta.promptTokens = (run.meta.promptTokens ?? 0) + (result.promptTokens ?? 0);
      run.meta.completionTokens =
        (run.meta.completionTokens ?? 0) + (result.completionTokens ?? 0);
      return result;
    } catch (error) {
      if (error instanceof RouterError) {
        if (error.kind === 'timeout') {
          throw new ApiError(504, 'timeout', 'Creating the lesson took too long.');
        }
        throw new ApiError(
          502,
          'provider_error',
          'The AI service is unavailable right now. Please try again.',
        );
      }
      throw error;
    }
  }
}

function describeSchemaError(error: unknown): string[] {
  const issues = (error as { issues?: { path: PropertyKey[]; message: string }[] }).issues;
  return (issues ?? [])
    .slice(0, 5)
    .map((i) => `${i.path.map(String).join('.') || '(root)'}: ${i.message}`);
}

function summary(meta: UsageMeta): Record<string, unknown> {
  return {
    model: meta.model,
    promptTokens: meta.promptTokens,
    completionTokens: meta.completionTokens,
    latencyMs: meta.latencyMs,
    repairs: meta.repairs,
  };
}

export const shortHash = (value: string): string =>
  createHash('sha256').update(value).digest('hex').slice(0, 10);

