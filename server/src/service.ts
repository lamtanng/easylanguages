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
  type Scene,
  type Sentence,
} from './schema.js';
import type { RequestKind, Store, UsageMeta } from './store.js';
import { dayKey, nextReset, type Clock } from './time.js';
import {
  coerceLesson,
  coerceParagraph,
  FOCUS_PHRASE_PROBLEM,
  QUALITY_PROBLEM,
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
  }): Promise<{ lesson: LessonContent; quota: QuotaInfo; models: string[] }> {
    const { config } = this.deps;
    let models: string[] = [];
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
        const out = await this.generate(run, {
          model: config.visionModel,
          system,
          messages,
          schemaName: 'lesson',
          jsonSchema: modelLessonJsonSchema,
          parse: (raw) => {
            const model = ModelLessonSchema.parse(coerceLesson(raw));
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
          // The photo part is fine but the paragraph keeps missing a focus
          // phrase: write only the paragraph again (text only, cheap).
          salvage: async (draft, problems) => {
            const soft = (p: string) => p.startsWith(QUALITY_PROBLEM);
            if (!problems.every((p) => soft(p) || p.startsWith(FOCUS_PHRASE_PROBLEM))) return null;
            // Only weak phrases left: the lesson is usable as it is.
            if (problems.every(soft)) return draft;
            const objects = draft.objects.map((o) => ({
              word: o.word,
              focusPhrase: o.phrases.find((p) => p.focus)?.english ?? "",
            }));
            if (objects.some((o) => o.focusPhrase === "")) return null;
            const paragraph = await this.generate(run, this.paragraphOptions(objects, draft.scene));
            return { ...draft, paragraph };
          },
        });
        models = [...(run.meta.models ?? [])];
        return out;
      },
    );
    return { lesson, quota: this.quota(args.installId), models };
  }

  async createParagraph(args: {
    installId: string;
    requestId: string;
    objects: { word: string; focusPhrase: string }[];
    scene?: Scene;
  }): Promise<{ paragraph: { sentences: Sentence[] }; quota: QuotaInfo }> {
    const { config } = this.deps;
    const paragraph = await this.run<{ sentences: Sentence[] }>(
      'paragraph',
      args,
      config.paragraphsPerDay,
      async (run) => this.generate(run, this.paragraphOptions(args.objects, args.scene)),
    );
    return { paragraph, quota: this.quota(args.installId) };
  }

  /** Text-only request for a paragraph, shared with the lesson salvage step. */
  private paragraphOptions(objects: { word: string; focusPhrase: string }[], scene?: Scene) {
    const focus = objects.map((o) => o.focusPhrase.trim());
    return {
      model: this.deps.config.textModel,
      system: PARAGRAPH_SYSTEM_PROMPT,
      messages: [
        { role: 'system' as const, content: PARAGRAPH_SYSTEM_PROMPT },
        paragraphUserMessage(objects, scene),
      ],
      schemaName: 'paragraph',
      jsonSchema: modelParagraphJsonSchema,
      parse: (raw: unknown) => {
        const sentences = normalizeSentences(ModelParagraphSchema.parse(coerceParagraph(raw)));
        return {
          value: { sentences },
          problems: paragraphProblems(sentences, focus),
        };
      },
    };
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
      /**
       * Last chance after the repair also failed: may return a fixed value
       * built from the last draft, or null to give up.
       */
      salvage?: (draft: T, problems: string[]) => Promise<T | null>;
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
      let draft: T | undefined;
      try {
        raw = extractJson(answer.text);
        const checked = options.parse(raw);
        if (checked.problems.length === 0) return checked.value;
        draft = checked.value;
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
        if (options.salvage && draft !== undefined) {
          const fixed = await options.salvage(draft, problems);
          if (fixed !== null) {
            this.deps.log('salvaged', { problemCount: problems.length });
            return fixed;
          }
        }
        this.deps.log('invalid_content', {
          problemCount: problems.length,
          ...(this.deps.config.logValidationDetails
            ? {
                problems: problems.slice(0, 5).map((p) => p.slice(0, 160)),
                answerShape: describeAnswerShape(answer.text),
              }
            : {}),
        });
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

  /** When the primary vision model may be tried again after an HTTP failure. */
  private primaryDownUntil = 0;

  private async callModel(
    run: Run,
    request: {
      model: string;
      messages: ChatMessage[];
      schemaName: string;
      schema: object;
    },
  ): Promise<CompletionResult> {
    const { config, store, clock, router, log } = this.deps;
    // The vision model may have a fallback for when its provider is down or
    // over quota (HTTP errors from the router). A fallback call is a real
    // model call, so it is counted against the daily cap too.
    const fallbacks = request.model === config.visionModel ? config.visionFallbackModels : [];
    // While the primary is known to be failing (a provider quota resets within
    // seconds), go straight to the fallbacks instead of failing every call first.
    const primaryDown = fallbacks.length > 0 && clock().getTime() < this.primaryDownUntil;
    const models = primaryDown ? fallbacks : [request.model, ...fallbacks];
    for (let i = 0; i < models.length; i++) {
      const model = models[i]!;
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
          model,
          signal: AbortSignal.timeout(remaining),
          // e.g. reasoning_effort: only the primary vision model gets these fields.
          extra: model === config.visionModel ? config.visionExtraBody : undefined,
        });
        run.meta.model = result.model ?? run.meta.model;
        const answered = result.model ?? model;
        run.meta.models ??= [];
        if (!run.meta.models.includes(answered)) run.meta.models.push(answered);
        run.meta.promptTokens = (run.meta.promptTokens ?? 0) + (result.promptTokens ?? 0);
        run.meta.completionTokens =
          (run.meta.completionTokens ?? 0) + (result.completionTokens ?? 0);
        return result;
      } catch (error) {
        if (!(error instanceof RouterError)) throw error;
        // Say why the router failed (HTTP status or connection error) so the
        // operator can fix it. The router's body is never logged.
        log('router_error', { kind: error.kind, detail: error.message, model });
        if (error.kind === 'timeout') {
          throw new ApiError(504, 'timeout', 'Creating the lesson took too long.');
        }
        if (error.kind === 'upstream' && i + 1 < models.length) {
          if (model === config.visionModel) {
            // Respect the provider's own wait, so a quota is not hammered while
            // it recovers; never less than the default cool-down or more than a
            // few minutes.
            const wait = Math.min(
              Math.max(error.retryAfterMs ?? 0, PRIMARY_COOLDOWN_MS),
              MAX_PRIMARY_COOLDOWN_MS,
            );
            this.primaryDownUntil = clock().getTime() + wait;
          }
          log('router_fallback', { from: model, to: models[i + 1] });
          continue;
        }
        throw new ApiError(
          502,
          'provider_error',
          'The AI service is unavailable right now. Please try again.',
        );
      }
    }
    throw new ApiError(502, 'provider_error', 'The AI service is unavailable right now.');
  }
}

/** How long the primary vision model is skipped after an HTTP error. */
const PRIMARY_COOLDOWN_MS = 15_000;
/** The longest the primary is skipped, whatever the provider asks. */
const MAX_PRIMARY_COOLDOWN_MS = 300_000;

/** Length and edges of a model answer, never its content (debug logging only). */
function describeAnswerShape(text: string): Record<string, unknown> {
  const t = text.trim();
  return {
    chars: t.length,
    first: t.slice(0, 1),
    last: t.slice(-1),
    fenced: t.startsWith('```'),
    braces: [...t].filter((c) => c === '{').length - [...t].filter((c) => c === '}').length,
  };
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

