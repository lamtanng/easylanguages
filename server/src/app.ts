import { Hono, type Context } from 'hono';
import { bodyLimit } from 'hono/body-limit';

import type { Config } from './config.js';
import { ApiError } from './errors.js';
import { prepareImage } from './image.js';
import { RateLimiter } from './ratelimit.js';
import { ParagraphRequestSchema } from './schema.js';
import { TEST_PAGE_HTML } from './test-page.js';
import type { AudioLinks, AudioService } from './tts.js';
import { shortHash, type LessonService, type Logger } from './service.js';
import type { Store } from './store.js';
import type { Clock } from './time.js';

/** How long a new lesson may wait for its main phrases to be spoken. */
const FIRST_AUDIO_WAIT_MS = 25_000;

export interface AppDeps {
  config: Config;
  store: Store;
  service: LessonService;
  clock: Clock;
  log: Logger;
  /** Present only when TTS_ENABLED. */
  audio?: AudioService;
}

type Env = { Variables: { installId: string } };

const REQUEST_ID = /^[A-Za-z0-9_-]{8,64}$/;

function fail(error: ApiError): Response {
  return Response.json(
    { error: { code: error.code, message: error.message, ...error.extra } },
    { status: error.status, headers: { 'cache-control': 'no-store' } },
  );
}

export function createApp(deps: AppDeps): Hono<Env> {
  const { config, store, service, clock, log, audio } = deps;
  const app = new Hono<Env>();
  const installLimiter = new RateLimiter(10, 3_600_000, clock);
  const apiLimiter = new RateLimiter(30, 60_000, clock);

  const clientIp = (c: Context): string => {
    if (config.trustProxy) {
      const forwarded = c.req.header('x-forwarded-for')?.split(',')[0]?.trim();
      if (forwarded) return forwarded;
    }
    const env = c.env as { incoming?: { socket?: { remoteAddress?: string } } } | undefined;
    return env?.incoming?.socket?.remoteAddress ?? 'unknown';
  };

  app.onError((error, c) => {
    if (error instanceof ApiError) return fail(error);
    log('internal_error', { name: error.name });
    return fail(new ApiError(500, 'provider_error', 'Something went wrong.'));
  });
  app.notFound(() => fail(new ApiError(404, 'invalid_request', 'Unknown endpoint.')));

  app.get('/healthz', (c) => c.json({ ok: true }));

  if (config.testPage) {
    // A browser client for trying the flow (also from a phone through the
    // tunnel). Only this page's own script may run, and it may only talk to
    // this server.
    app.get('/test', (c) =>
      c.html(TEST_PAGE_HTML, 200, {
        'cache-control': 'no-store',
        'content-security-policy':
          "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; " +
          "img-src 'self' blob: data:; connect-src 'self'; base-uri 'none'; " +
          "form-action 'none'; frame-ancestors 'none'",
      }),
    );
  }

  /** Audio links for every spoken text, most useful first; none when TTS is off. */
  const audioFor = (texts: string[]): { audio?: Record<string, AudioLinks> } => {
    if (!audio) return {};
    return { audio: audio.requestAll([...new Set(texts)]) };
  };

  app.use('/v1/*', async (c, next) => {
    if (!apiLimiter.take(clientIp(c))) {
      throw new ApiError(429, 'rate_limited', 'Too many requests. Please slow down.');
    }
    c.header('cache-control', 'no-store');
    await next();
  });

  app.post('/v1/installs', (c) => {
    if (!installLimiter.take(clientIp(c))) {
      throw new ApiError(429, 'rate_limited', 'Too many registrations from this network.');
    }
    const { installId, token } = store.createInstall(clock());
    log('install_created', { install: shortHash(installId) });
    return c.json({ installId, token, quota: service.quota(installId) }, 201);
  });

  const auth = async (c: Context<Env>, next: () => Promise<void>) => {
    const header = c.req.header('authorization') ?? '';
    const token = header.startsWith('Bearer ') ? header.slice(7).trim() : '';
    const installId = token ? store.authenticate(token) : null;
    if (!installId) {
      throw new ApiError(401, 'unauthorized', 'Missing or invalid token.');
    }
    c.set('installId', installId);
    await next();
  };

  app.get('/v1/quota', auth, (c) => c.json(service.quota(c.get('installId'))));

  app.post(
    '/v1/lessons',
    auth,
    bodyLimit({
      maxSize: config.maxImageBytes + 100_000,
      onError: () => fail(new ApiError(413, 'invalid_image', 'The photo is too large.')),
    }),
    async (c) => {
      const form = await c.req.parseBody().catch(() => null);
      const requestId = typeof form?.requestId === 'string' ? form.requestId : '';
      if (!REQUEST_ID.test(requestId)) {
        throw new ApiError(400, 'invalid_request', 'requestId is missing or malformed.');
      }
      const file = form?.image;
      if (!(file instanceof File)) {
        throw new ApiError(400, 'invalid_request', 'An "image" file is required.');
      }
      if (file.size > config.maxImageBytes) {
        throw new ApiError(413, 'invalid_image', 'The photo is too large.');
      }
      const image = await prepareImage(Buffer.from(await file.arrayBuffer()));
      if (!image) {
        throw new ApiError(400, 'invalid_image', 'Send a valid JPEG or PNG photo.');
      }
      const { lesson, quota, models } = await service.createLesson({
        installId: c.get('installId'),
        requestId,
        image,
      });
      // Which model(s) answered is only shown to the browser test page.
      const focus = lesson.objects.flatMap((o) => o.phrases.filter((p) => p.focus));
      const rest = lesson.objects.flatMap((o) => o.phrases.filter((p) => !p.focus));
      const texts = [
        ...focus.map((p) => p.english),
        ...lesson.paragraph.sentences.map((s) => s.english),
        ...rest.map((p) => p.english),
        ...lesson.objects.map((o) => o.word),
      ];
      const links = audioFor(texts);
      // The phrases people tap first are ready when the lesson appears; the rest
      // is made in the background.
      await audio?.whenSpoken(focus.map((p) => p.english), 'normal', FIRST_AUDIO_WAIT_MS);
      return c.json({ requestId, lesson, quota, ...links, ...(config.testPage ? { debug: { models } } : {}) });
    },
  );

  app.post('/v1/lessons/paragraph', auth, bodyLimit({
    maxSize: 20_000,
    onError: () => fail(new ApiError(413, 'invalid_request', 'The request is too large.')),
  }), async (c) => {
    const body = await c.req.json().catch(() => null);
    const parsed = ParagraphRequestSchema.safeParse(body);
    if (!parsed.success) {
      throw new ApiError(400, 'invalid_request', 'The paragraph request is malformed.');
    }
    const { paragraph, quota } = await service.createParagraph({
      installId: c.get('installId'),
      requestId: parsed.data.requestId,
      objects: parsed.data.objects,
      scene: parsed.data.scene,
    });
    const texts = paragraph.sentences.map((s) => s.english);
    return c.json({ requestId: parsed.data.requestId, paragraph, quota, ...audioFor(texts) });
  });

  if (audio) {
    // Audio is served only once made; the app falls back to the device voice on 404.
    const audioResponse = (c: Context<Env>, clip: Buffer | null) => {
      if (!clip) throw new ApiError(404, 'invalid_request', 'This audio is not available.');
      return c.body(new Uint8Array(clip), 200, {
        'content-type': 'audio/mpeg',
        'cache-control': 'private, max-age=31536000, immutable',
      });
    };
    app.get('/v1/audio/:key', auth, async (c) =>
      audioResponse(c, await audio.read(c.req.param('key') ?? '')),
    );
    // By text, so the app needs no stored links: a lesson saved on the phone
    // last week still finds its audio. This only looks up; it never makes any.
    app.get('/v1/audio', auth, async (c) => {
      const text = (c.req.query('text') ?? '').trim();
      if (text === '' || text.length > 300) {
        throw new ApiError(400, 'invalid_request', 'A "text" of 1 to 300 characters is required.');
      }
      const speed = c.req.query('speed') === 'slow' ? 'slow' : 'normal';
      return audioResponse(c, await audio.read(audio.key(text, speed)));
    });
  }

  return app;
}
