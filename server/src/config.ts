import { z } from 'zod';

const bool = z
  .enum(['true', 'false'])
  .default('false')
  .transform((v) => v === 'true');

/** A JSON object of extra request fields, e.g. {"reasoning_effort":"low"}. */
const jsonObject = z
  .string()
  .optional()
  .transform((value, ctx) => {
    if (value === undefined || value.trim() === '') return undefined;
    try {
      const parsed: unknown = JSON.parse(value);
      if (typeof parsed === 'object' && parsed !== null && !Array.isArray(parsed)) {
        return parsed as Record<string, unknown>;
      }
    } catch {
      // falls through to the issue below
    }
    ctx.addIssue({ code: 'custom', message: 'must be a JSON object' });
    return z.NEVER;
  });

const Env = z.object({
  PORT: z.coerce.number().int().min(1).max(65535).default(8080),
  ROUTER_BASE_URL: z.string().url(),
  ROUTER_API_KEY: z.string().min(1),
  VISION_MODEL: z.string().min(1),
  VISION_EXTRA_BODY: jsonObject,
  VISION_FALLBACK_MODEL: z
    .string()
    .optional()
    .transform((value) =>
      (value ?? '').split(',').map((name) => name.trim()).filter((name) => name !== ''),
    ),
  TEXT_MODEL: z.string().min(1).optional(),
  DB_PATH: z.string().default('./data/server.sqlite'),
  LESSONS_PER_DAY: z.coerce.number().int().min(1).default(3),
  PARAGRAPHS_PER_DAY: z.coerce.number().int().min(1).default(10),
  QUOTA_TIMEZONE: z.string().default('Asia/Ho_Chi_Minh'),
  DAILY_GLOBAL_LIMIT: z.coerce.number().int().min(1).default(200),
  MAX_OBJECTS: z.coerce.number().int().min(1).max(8).default(8),
  MAX_IMAGE_BYTES: z.coerce.number().int().min(10_000).default(4_000_000),
  REQUEST_TIMEOUT_MS: z.coerce.number().int().min(1000).default(60_000),
  RESULT_TTL_HOURS: z.coerce.number().min(1).default(24),
  TRUST_PROXY: bool,
  LOG_VALIDATION_DETAILS: bool,
  TEST_PAGE: bool,
  TTS_ENABLED: bool,
  TTS_VOICE: z.string().min(1).default('af_heart'),
  AUDIO_DIR: z.string().default('./data/audio'),
  MODEL_CACHE_DIR: z.string().optional(),
});

export interface Config {
  port: number;
  routerBaseUrl: string;
  routerApiKey: string;
  visionModel: string;
  /** Extra fields sent with every call to the vision model (e.g. reasoning_effort). */
  visionExtraBody?: Record<string, unknown>;
  /**
   * Tried in order, without the extra body, when the vision model fails with an
   * HTTP error (from VISION_FALLBACK_MODEL, comma separated).
   */
  visionFallbackModels: string[];
  textModel: string;
  dbPath: string;
  lessonsPerDay: number;
  paragraphsPerDay: number;
  quotaTimezone: string;
  dailyGlobalLimit: number;
  maxObjects: number;
  maxImageBytes: number;
  requestTimeoutMs: number;
  resultTtlMs: number;
  trustProxy: boolean;
  logValidationDetails: boolean;
  /** Serves the browser test page at /test. Off unless asked for. */
  testPage: boolean;
  /** Speak lesson text with Kokoro on this server (off unless asked for). */
  ttsEnabled: boolean;
  ttsVoice: string;
  audioDir: string;
  /** Where the Kokoro model files are downloaded to; the library's own folder if unset. */
  modelCacheDir?: string;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const parsed = Env.safeParse(env);
  if (!parsed.success) {
    const problems = parsed.error.issues
      .map((i) => `${i.path.join('.')}: ${i.message}`)
      .join('; ');
    throw new Error(`Invalid configuration: ${problems}`);
  }
  const e = parsed.data;
  // Fail early on a bad timezone instead of on the first quota check.
  new Intl.DateTimeFormat('en-CA', { timeZone: e.QUOTA_TIMEZONE });
  return {
    port: e.PORT,
    routerBaseUrl: e.ROUTER_BASE_URL.replace(/\/+$/, ''),
    routerApiKey: e.ROUTER_API_KEY,
    visionModel: e.VISION_MODEL,
    visionExtraBody: e.VISION_EXTRA_BODY,
    visionFallbackModels: e.VISION_FALLBACK_MODEL,
    textModel: e.TEXT_MODEL ?? e.VISION_MODEL,
    dbPath: e.DB_PATH,
    lessonsPerDay: e.LESSONS_PER_DAY,
    paragraphsPerDay: e.PARAGRAPHS_PER_DAY,
    quotaTimezone: e.QUOTA_TIMEZONE,
    dailyGlobalLimit: e.DAILY_GLOBAL_LIMIT,
    maxObjects: e.MAX_OBJECTS,
    maxImageBytes: e.MAX_IMAGE_BYTES,
    requestTimeoutMs: e.REQUEST_TIMEOUT_MS,
    resultTtlMs: e.RESULT_TTL_HOURS * 3_600_000,
    trustProxy: e.TRUST_PROXY,
    logValidationDetails: e.LOG_VALIDATION_DETAILS,
    testPage: e.TEST_PAGE,
    ttsEnabled: e.TTS_ENABLED,
    ttsVoice: e.TTS_VOICE,
    audioDir: e.AUDIO_DIR,
    modelCacheDir: e.MODEL_CACHE_DIR,
  };
}
