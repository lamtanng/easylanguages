import { readFileSync } from 'node:fs';
import sharp from 'sharp';
import { describe, expect, it } from 'vitest';

import { RouterError, type CompletionRequest } from '../src/router-client.js';
import {
  exifSegment,
  jpeg,
  makeHarness,
  sampleModelLesson,
  sampleParagraph,
} from './helpers.js';

const json = async (res: Response) => (await res.json()) as Record<string, any>;

const badParagraph = {
  sentences: [{ english: 'I sit at my desk.', vietnamese: 'Tôi ngồi ở bàn.', ipa: '/aɪ sɪt/' }],
};

describe('installs and auth', () => {
  it('registers an install and reports its quota', async () => {
    const h = makeHarness([sampleModelLesson]);
    const res = await h.app.request('/v1/installs', { method: 'POST' });
    expect(res.status).toBe(201);
    const body = await json(res);
    expect(body.token).toContain(`${body.installId}.`);
    expect(body.quota).toMatchObject({ limit: 3, used: 0, remaining: 3, timezone: 'Asia/Ho_Chi_Minh' });
    expect(body.quota.resetsAt).toBe('2026-12-15T17:00:00.000Z');

    const quota = await h.app.request('/v1/quota', {
      headers: { authorization: `Bearer ${body.token}` },
    });
    expect(quota.status).toBe(200);
  });

  it('rejects missing and forged tokens', async () => {
    const h = makeHarness([sampleModelLesson]);
    expect((await h.app.request('/v1/quota')).status).toBe(401);
    const forged = await h.app.request('/v1/quota', {
      headers: { authorization: 'Bearer abc.def' },
    });
    expect(forged.status).toBe(401);
    expect((await json(forged)).error.code).toBe('unauthorized');
    const lesson = await h.postLesson('abc.def', 'request-0001');
    expect(lesson.status).toBe(401);
    expect(h.router.calls).toHaveLength(0);
  });

  it('limits registrations per network', async () => {
    const h = makeHarness([sampleModelLesson]);
    for (let i = 0; i < 10; i++) {
      expect((await h.app.request('/v1/installs', { method: 'POST' })).status).toBe(201);
    }
    const res = await h.app.request('/v1/installs', { method: 'POST' });
    expect(res.status).toBe(429);
    expect((await json(res)).error.code).toBe('rate_limited');
  });

  it('serves a health check and a JSON 404', async () => {
    const h = makeHarness([sampleModelLesson]);
    expect(await json(await h.app.request('/healthz'))).toEqual({ ok: true });
    const missing = await h.app.request('/nope');
    expect(missing.status).toBe(404);
  });
});

describe('POST /v1/lessons', () => {
  it('shows the model an upright picture, whatever orientation flag the phone left', async () => {
    // A portrait iPhone shot: landscape pixels with EXIF orientation 6.
    const stored = await sharp({
      create: { width: 60, height: 40, channels: 3, background: { r: 0, g: 0, b: 255 } },
    })
      .withMetadata({ orientation: 6 })
      .jpeg()
      .toBuffer();
    const h = makeHarness([sampleModelLesson]);
    const token = await h.install();
    expect((await h.postLesson(token, 'request-0001', stored)).status).toBe(200);
    const parts = h.router.calls[0]!.messages.flatMap((m) => (typeof m.content === 'string' ? [] : m.content));
    const image = parts.find((p) => p.type === 'image_url') as { image_url: { url: string } };
    const sent = Buffer.from(image.image_url.url.split(',')[1]!, 'base64');
    const meta = await sharp(sent).metadata();
    // The app shows it 40 wide and 60 high; the points the model gives are in that frame.
    expect([meta.width, meta.height]).toEqual([40, 60]);
    expect(meta.orientation).toBeUndefined();
  });

  it('creates a lesson, strips photo metadata and uses one quota slot', async () => {
    const h = makeHarness([sampleModelLesson]);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001', jpeg([exifSegment()]));
    expect(res.status).toBe(200);
    const body = await json(res);
    expect(body.requestId).toBe('request-0001');
    expect(body.lesson.objects.map((o: { id: string }) => o.id)).toEqual(['desk', 'laptop', 'cup']);
    expect(body.lesson.objects[0].phrases[0]).toMatchObject({ id: 'at-my-desk', focus: true });
    expect(body.quota).toMatchObject({ used: 1, remaining: 2 });

    expect(h.router.calls).toHaveLength(1);
    const call = h.router.calls[0] as CompletionRequest;
    expect(call.model).toBe('vision-combo');
    const user = call.messages.at(-1)!;
    const parts = user.content as { type: string; image_url?: { url: string } }[];
    const url = parts.find((p) => p.type === 'image_url')!.image_url!.url;
    expect(url.startsWith('data:image/jpeg;base64,')).toBe(true);
    const sent = Buffer.from(url.split(',')[1]!, 'base64');
    expect(sent.includes(Buffer.from('GPS-LATITUDE'))).toBe(false);
  });

  it('matches the response contract fixture shared with the app', async () => {
    const h = makeHarness([sampleModelLesson]);
    const token = await h.install();
    const body = await json(await h.postLesson(token, 'request-0001'));
    const fixture = JSON.parse(
      readFileSync(new URL('./fixtures/lesson_response.json', import.meta.url), 'utf8'),
    );
    expect(body.lesson).toEqual(fixture.lesson);
  });

  it('replays the same request without a model call or a new slot', async () => {
    const h = makeHarness([sampleModelLesson]);
    const token = await h.install();
    const first = await json(await h.postLesson(token, 'request-0001'));
    const second = await json(await h.postLesson(token, 'request-0001'));
    expect(second.lesson).toEqual(first.lesson);
    expect(second.quota).toMatchObject({ used: 1, remaining: 2 });
    expect(h.router.calls).toHaveLength(1);
  });

  it('stops at the daily limit, before any model call, then resets next day', async () => {
    const h = makeHarness([sampleModelLesson]);
    const token = await h.install();
    for (const id of ['request-0001', 'request-0002', 'request-0003']) {
      expect((await h.postLesson(token, id)).status).toBe(200);
    }
    const blocked = await h.postLesson(token, 'request-0004');
    expect(blocked.status).toBe(429);
    const body = await json(blocked);
    expect(body.error.code).toBe('quota_exceeded');
    expect(body.error.quota).toMatchObject({ remaining: 0, resetsAt: '2026-12-15T17:00:00.000Z' });
    expect(h.router.calls).toHaveLength(3);

    h.setNow(new Date('2026-12-16T08:00:00+07:00'));
    expect((await h.postLesson(token, 'request-0004')).status).toBe(200);
  });

  it('does not charge a failed attempt, and a retry with the same id works', async () => {
    const h = makeHarness([new RouterError('upstream', 'down'), sampleModelLesson]);
    const token = await h.install();
    const failed = await h.postLesson(token, 'request-0001');
    expect(failed.status).toBe(502);
    expect((await json(failed)).error.code).toBe('provider_error');
    expect(h.service.quota(h.store.authenticate(token)!)).toMatchObject({ used: 0, remaining: 3 });

    const retry = await h.postLesson(token, 'request-0001');
    expect(retry.status).toBe(200);
    expect((await json(retry)).quota.used).toBe(1);
  });

  it('repairs invalid content once, without sending the photo again', async () => {
    const wrong = structuredClone(sampleModelLesson);
    wrong.paragraph.sentences = wrong.paragraph.sentences.slice(0, 1);
    const h = makeHarness([wrong, sampleModelLesson]);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    expect(res.status).toBe(200);
    expect(h.router.calls).toHaveLength(2);
    const repairCall = h.router.calls[1]!;
    expect(JSON.stringify(repairCall.messages)).not.toContain('image_url');
    expect(JSON.stringify(repairCall.messages)).toContain('use my laptop');
  });

  it('accepts a paragraph given as a bare array of sentences', async () => {
    const bare = { ...sampleModelLesson, paragraph: sampleModelLesson.paragraph.sentences };
    const h = makeHarness([bare]);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    expect(res.status).toBe(200);
    expect(h.router.calls).toHaveLength(1);
    expect((await json(res)).lesson.paragraph.sentences).toHaveLength(3);
  });

  it('accepts a regenerated paragraph given as a bare array', async () => {
    const h = makeHarness([sampleParagraph.sentences]);
    const token = await h.install();
    const res = await h.postParagraph(token, {
      requestId: 'request-0009',
      objects: [{ word: 'desk', focusPhrase: 'at my desk' }],
    });
    expect(res.status).toBe(200);
  });

  it('sends the extra body fields to the vision model only', async () => {
    const h = makeHarness([sampleModelLesson], {
      visionExtraBody: { reasoning_effort: 'low' },
    });
    const token = await h.install();
    expect((await h.postLesson(token, 'request-0001')).status).toBe(200);
    expect(h.router.calls[0]!.extra).toEqual({ reasoning_effort: 'low' });

    await h.postParagraph(token, {
      requestId: 'request-0002',
      objects: [{ word: 'desk', focusPhrase: 'at my desk' }],
    });
    // The paragraph step uses the text model, which gets no extra fields.
    expect(h.router.calls[1]!.model).toBe('text-combo');
    expect(h.router.calls[1]!.extra).toBeUndefined();
  });

  it('repairs text that is not JSON', async () => {
    const h = makeHarness(['Sorry, I cannot do that.', sampleModelLesson]);
    const token = await h.install();
    expect((await h.postLesson(token, 'request-0001')).status).toBe(200);
    expect(h.router.calls).toHaveLength(2);
  });

  it('salvages a lesson whose only flaw is the paragraph, with a text-only call', async () => {
    const wrong = structuredClone(sampleModelLesson);
    wrong.paragraph.sentences = wrong.paragraph.sentences.slice(0, 1);
    const h = makeHarness([wrong, wrong, sampleParagraph]);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    expect(res.status).toBe(200);
    const body = await json(res);
    expect(body.lesson.paragraph.sentences).toHaveLength(3);
    expect(body.lesson.objects).toHaveLength(3);
    expect(body.quota.used).toBe(1);
    expect(h.router.calls).toHaveLength(3);
    const salvageCall = h.router.calls[2]!;
    expect(salvageCall.model).toBe('text-combo');
    expect(JSON.stringify(salvageCall.messages)).not.toContain('image_url');
    expect(JSON.stringify(salvageCall.messages)).toContain('use my laptop');
  });

  it('does not charge the lesson when the salvaged paragraph is also wrong', async () => {
    const wrong = structuredClone(sampleModelLesson);
    wrong.paragraph.sentences = wrong.paragraph.sentences.slice(0, 1);
    const h = makeHarness([wrong, wrong, wrong.paragraph]);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    expect(res.status).toBe(422);
    expect((await json(res)).error.code).toBe('invalid_content');
    expect(h.router.calls).toHaveLength(4);
    expect(h.service.quota(h.store.authenticate(token)!).used).toBe(0);
  });

  it('does not salvage a lesson that is wrong somewhere other than the paragraph', async () => {
    const wrong = structuredClone(sampleModelLesson);
    wrong.objects[0]!.wordIpa = ' ';
    const h = makeHarness([wrong]);
    const token = await h.install();
    expect((await h.postLesson(token, 'request-0001')).status).toBe(422);
    expect(h.router.calls).toHaveLength(2);
  });

  it('gives up after one repair and does not charge the lesson', async () => {
    const wrong = structuredClone(sampleModelLesson);
    wrong.objects[0]!.wordIpa = ' ';
    const h = makeHarness([wrong]);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    expect(res.status).toBe(422);
    expect((await json(res)).error.code).toBe('invalid_content');
    expect(h.router.calls).toHaveLength(2);
    expect(h.service.quota(h.store.authenticate(token)!).used).toBe(0);
  });

  it('answers no_objects without a repair attempt', async () => {
    const h = makeHarness([{ objects: [], paragraph: { sentences: [] } }]);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    expect(res.status).toBe(422);
    expect((await json(res)).error.code).toBe('no_objects');
    expect(h.router.calls).toHaveLength(1);
  });

  it('times out slow models with 504', async () => {
    const h = makeHarness(
      [
        (req: CompletionRequest) =>
          new Promise((_, reject) =>
            req.signal.addEventListener('abort', () =>
              reject(new RouterError('timeout', 'slow')),
            ),
          ),
      ],
      { requestTimeoutMs: 1000 },
    );
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    expect(res.status).toBe(504);
    expect((await json(res)).error.code).toBe('timeout');
  });

  it('refuses a duplicate that is still running', async () => {
    let release!: () => void;
    const gate = new Promise<void>((resolve) => (release = resolve));
    const h = makeHarness([
      async () => {
        await gate;
        return { text: JSON.stringify(sampleModelLesson), model: 'm' };
      },
    ]);
    const token = await h.install();
    const first = h.postLesson(token, 'request-0001');
    await new Promise((r) => setTimeout(r, 20));
    const second = await h.postLesson(token, 'request-0001');
    expect(second.status).toBe(409);
    expect((await json(second)).error.code).toBe('in_progress');
    release();
    expect((await first).status).toBe(200);
    expect(h.router.calls).toHaveLength(1);
  });

  it('cannot be pushed past the limit by parallel requests', async () => {
    let release!: () => void;
    const gate = new Promise<void>((resolve) => (release = resolve));
    const h = makeHarness(
      [
        async () => {
          await gate;
          return { text: JSON.stringify(sampleModelLesson), model: 'm' };
        },
      ],
      { lessonsPerDay: 2 },
    );
    const token = await h.install();
    const running = ['request-0001', 'request-0002'].map((id) => h.postLesson(token, id));
    await new Promise((r) => setTimeout(r, 20));
    expect((await h.postLesson(token, 'request-0003')).status).toBe(429);
    release();
    expect((await Promise.all(running)).map((r) => r.status)).toEqual([200, 200]);
  });

  it('enforces the global budget cap, repairs included', async () => {
    const wrong = structuredClone(sampleModelLesson);
    wrong.paragraph.sentences = [];
    const h = makeHarness([wrong, sampleModelLesson], { dailyGlobalLimit: 1 });
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    expect(res.status).toBe(503);
    expect((await json(res)).error.code).toBe('service_busy');
    expect(h.router.calls).toHaveLength(1);
    // Once the cap is hit no new request reaches the model at all.
    expect((await h.postLesson(token, 'request-0002')).status).toBe(503);
    expect(h.router.calls).toHaveLength(1);
  });

  describe('vision fallback model', () => {
    const settings = {
      visionExtraBody: { reasoning_effort: 'low' },
      visionFallbackModels: ['fallback-combo'],
    };

    it('retries once with the fallback when the provider answers an HTTP error', async () => {
      const h = makeHarness([new RouterError('upstream', 'Router answered HTTP 503.'), sampleModelLesson], settings);
      const token = await h.install();
      const res = await h.postLesson(token, 'request-0001');
      expect(res.status).toBe(200);
      expect(h.router.calls.map((c) => c.model)).toEqual(['vision-combo', 'fallback-combo']);
      // The extra body belongs to the primary model only.
      expect(h.router.calls[0]!.extra).toEqual({ reasoning_effort: 'low' });
      expect(h.router.calls[1]!.extra).toBeUndefined();
      expect((await json(res)).quota.used).toBe(1);
    });

    it('skips the failing primary for 15 s, then tries it again', async () => {
      const down = new RouterError('upstream', 'Router answered HTTP 503.');
      const h = makeHarness([down, sampleModelLesson, sampleModelLesson, sampleModelLesson], settings);
      const token = await h.install();
      expect((await h.postLesson(token, 'request-0001')).status).toBe(200);
      expect(h.router.calls.map((c) => c.model)).toEqual(['vision-combo', 'fallback-combo']);

      // Five seconds later the primary is still skipped: one call, straight to the fallback.
      h.setNow(new Date('2026-12-15T10:00:05+07:00'));
      expect((await h.postLesson(token, 'request-0002')).status).toBe(200);
      expect(h.router.calls.map((c) => c.model)).toEqual([
        'vision-combo',
        'fallback-combo',
        'fallback-combo',
      ]);

      // After the cool-down the primary is tried first again.
      h.setNow(new Date('2026-12-15T10:00:20+07:00'));
      expect((await h.postLesson(token, 'request-0003')).status).toBe(200);
      expect(h.router.calls[3]!.model).toBe('vision-combo');
    });

    it('keeps skipping the primary for as long as the provider asked, up to 5 minutes', async () => {
      const quota = new RouterError('upstream', 'Router answered HTTP 503.', 120_000);
      const h = makeHarness([quota, sampleModelLesson, sampleModelLesson, sampleModelLesson], settings);
      const token = await h.install();
      expect((await h.postLesson(token, 'request-0001')).status).toBe(200);

      // Past the default 15 s but inside the 2 minutes the provider asked for.
      h.setNow(new Date('2026-12-15T10:01:00+07:00'));
      expect((await h.postLesson(token, 'request-0002')).status).toBe(200);
      expect(h.router.calls.map((c) => c.model)).toEqual([
        'vision-combo',
        'fallback-combo',
        'fallback-combo',
      ]);

      h.setNow(new Date('2026-12-15T10:02:10+07:00'));
      expect((await h.postLesson(token, 'request-0003')).status).toBe(200);
      expect(h.router.calls[3]!.model).toBe('vision-combo');
    });

    it('never skips the primary for longer than 5 minutes', async () => {
      const longWait = new RouterError('upstream', 'Router answered HTTP 503.', 3_600_000);
      const h = makeHarness([longWait, sampleModelLesson, sampleModelLesson], settings);
      const token = await h.install();
      expect((await h.postLesson(token, 'request-0001')).status).toBe(200);
      h.setNow(new Date('2026-12-15T10:05:10+07:00'));
      expect((await h.postLesson(token, 'request-0002')).status).toBe(200);
      expect(h.router.calls[2]!.model).toBe('vision-combo');
    });

    it('tries a chain of fallbacks in order', async () => {
      const down = new RouterError('upstream', 'Router answered HTTP 503.');
      const h = makeHarness([down, down, sampleModelLesson], {
        ...settings,
        visionFallbackModels: ['second-combo', 'third-combo'],
      });
      const token = await h.install();
      expect((await h.postLesson(token, 'request-0001')).status).toBe(200);
      expect(h.router.calls.map((c) => c.model)).toEqual([
        'vision-combo',
        'second-combo',
        'third-combo',
      ]);
      // While the primary is skipped the next request starts at the first fallback.
      expect((await h.postLesson(token, 'request-0002')).status).toBe(200);
      expect(h.router.calls[3]!.model).toBe('second-combo');
    });

    it('does not fall back on a timeout, which would only take longer', async () => {
      const h = makeHarness([new RouterError('timeout', 'slow')], settings);
      const token = await h.install();
      const res = await h.postLesson(token, 'request-0001');
      expect(res.status).toBe(504);
      expect(h.router.calls).toHaveLength(1);
    });

    it('fails with provider_error when the fallback fails too, and charges nothing', async () => {
      const h = makeHarness([new RouterError('upstream', 'HTTP 503')], settings);
      const token = await h.install();
      const res = await h.postLesson(token, 'request-0001');
      expect(res.status).toBe(502);
      expect(h.router.calls).toHaveLength(2);
      expect(h.service.quota(h.store.authenticate(token)!).used).toBe(0);
    });

    it('counts the fallback call against the daily cap', async () => {
      const h = makeHarness(
        [new RouterError('upstream', 'HTTP 503'), sampleModelLesson],
        { ...settings, dailyGlobalLimit: 1 },
      );
      const token = await h.install();
      const res = await h.postLesson(token, 'request-0001');
      expect(res.status).toBe(503);
      expect((await json(res)).error.code).toBe('service_busy');
      expect(h.router.calls).toHaveLength(1);
    });

    it('is not used for the paragraph step, which has its own text model', async () => {
      const h = makeHarness([new RouterError('upstream', 'HTTP 503')], settings);
      const token = await h.install();
      const res = await h.postParagraph(token, {
        requestId: 'request-0009',
        objects: [{ word: 'desk', focusPhrase: 'at my desk' }],
      });
      expect(res.status).toBe(502);
      expect(h.router.calls).toHaveLength(1);
      expect(h.router.calls[0]!.model).toBe('text-combo');
    });
  });

  describe('browser test page', () => {
    it('is not served unless TEST_PAGE is on', async () => {
      const h = makeHarness([sampleModelLesson]);
      expect((await h.app.request('/test')).status).toBe(404);
    });

    it('is served as HTML that may only run its own script and call this server', async () => {
      const h = makeHarness([sampleModelLesson], { testPage: true });
      const res = await h.app.request('/test');
      expect(res.status).toBe(200);
      expect(res.headers.get('content-type')).toContain('text/html');
      const csp = res.headers.get('content-security-policy')!;
      expect(csp).toContain("default-src 'none'");
      expect(csp).toContain("connect-src 'self'");
      expect(csp).toContain("frame-ancestors 'none'");
      expect(res.headers.get('cache-control')).toBe('no-store');
      const html = await res.text();
      expect(html).toContain('/v1/lessons');
      expect(html).toContain('/v1/lessons/paragraph');
      expect(html).toContain('capture="environment"');
    });

    it('tells the page which models answered, and only when the page is on', async () => {
      const on = makeHarness([sampleModelLesson], { testPage: true });
      const body = await json(await on.postLesson(await on.install(), 'request-0001'));
      expect(body.debug).toEqual({ models: ['fake-model'] });

      const off = makeHarness([sampleModelLesson]);
      const plain = await json(await off.postLesson(await off.install(), 'request-0001'));
      expect(plain).not.toHaveProperty('debug');
    });

    it('lists every model used when a fallback answered', async () => {
      const h = makeHarness(
        [new RouterError('upstream', 'HTTP 503'), sampleModelLesson],
        { testPage: true, visionFallbackModels: ['fallback-combo'] },
      );
      const body = await json(await h.postLesson(await h.install(), 'request-0001'));
      // Only models that answered are listed; the failed primary is not.
      expect(body.debug.models).toEqual(['fake-model']);
    });

    it('has a script that parses, and never puts server text on the page as HTML', async () => {
      const h = makeHarness([sampleModelLesson], { testPage: true });
      const html = await (await h.app.request('/test')).text();
      const script = /<script>([\s\S]*)<\/script>/.exec(html)![1]!;
      // Compiles without running; a syntax error would break the whole page.
      expect(() => new Function(script)).not.toThrow();
      expect(script).not.toMatch(/innerHTML|outerHTML|insertAdjacentHTML|document\.write|eval\(/);
    });
  });

  it('rejects bad uploads before any model call', async () => {
    const h = makeHarness([sampleModelLesson]);
    const token = await h.install();

    const notImage = await h.postLesson(token, 'request-0001', Buffer.from('hello world'));
    expect(notImage.status).toBe(400);
    expect((await json(notImage)).error.code).toBe('invalid_image');

    const huge = await h.postLesson(token, 'request-0002', Buffer.concat([jpeg(), Buffer.alloc(150_000)]));
    expect(huge.status).toBe(413);
    expect((await json(huge)).error.code).toBe('invalid_image');

    const badId = await h.postLesson(token, 'x');
    expect(badId.status).toBe(400);
    expect((await json(badId)).error.code).toBe('invalid_request');

    const form = new FormData();
    form.append('requestId', 'request-0003');
    const noImage = await h.app.request('/v1/lessons', {
      method: 'POST',
      headers: { authorization: `Bearer ${token}` },
      body: form,
    });
    expect(noImage.status).toBe(400);
    expect(h.router.calls).toHaveLength(0);
  });

  it('does not leak internal details on unexpected errors', async () => {
    const h = makeHarness([() => Promise.reject(new TypeError('secret detail'))]);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    expect(res.status).toBe(500);
    expect(JSON.stringify(await json(res))).not.toContain('secret detail');
    // The slot is released, so the learner can retry.
    expect(h.service.quota(h.store.authenticate(token)!).used).toBe(0);
  });
});

describe('POST /v1/lessons/paragraph', () => {
  const body = (requestId: string) => ({
    requestId,
    objects: [
      { word: 'desk', focusPhrase: 'at my desk' },
      { word: 'cup', focusPhrase: 'a cup of tea' },
    ],
  });

  it('writes a new paragraph from text only and leaves lesson quota alone', async () => {
    const h = makeHarness([sampleParagraph]);
    const token = await h.install();
    const res = await h.postParagraph(token, body('request-0001'));
    expect(res.status).toBe(200);
    const data = await json(res);
    expect(data.paragraph.sentences).toHaveLength(3);
    expect(data.quota).toMatchObject({ used: 0, remaining: 3 });
    const call = h.router.calls[0]!;
    expect(call.model).toBe('text-combo');
    expect(JSON.stringify(call.messages)).not.toContain('image_url');
  });

  it('repairs a paragraph that misses a focus phrase', async () => {
    const h = makeHarness([badParagraph, sampleParagraph]);
    const token = await h.install();
    expect((await h.postParagraph(token, body('request-0001'))).status).toBe(200);
    expect(h.router.calls).toHaveLength(2);
  });

  it('has its own small daily limit and validates input', async () => {
    const h = makeHarness([sampleParagraph]);
    const token = await h.install();
    expect((await h.postParagraph(token, body('request-0001'))).status).toBe(200);
    expect((await h.postParagraph(token, body('request-0002'))).status).toBe(200);
    expect((await h.postParagraph(token, body('request-0003'))).status).toBe(429);
    expect((await h.postParagraph(token, { requestId: 'short' })).status).toBe(400);
    expect((await h.postParagraph(token, { requestId: 'request-0009', objects: [] })).status).toBe(400);
  });
});

describe('weak phrases', () => {
  const weak = () => {
    const lesson = structuredClone(sampleModelLesson);
    lesson.objects[1]!.phrases[1]!.english = 'on the laptop';
    return lesson;
  };

  it('uses the repaired phrase when the repair fixes it', async () => {
    const h = makeHarness([weak(), sampleModelLesson]);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    expect(res.status).toBe(200);
    expect(JSON.stringify(h.router.calls[1]!.messages)).toContain('on the laptop');
    expect(JSON.stringify((await json(res)).lesson)).not.toContain('on the laptop');
  });

  it('accepts the lesson when the weak phrase is still there after the repair', async () => {
    const h = makeHarness([weak()]);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    expect(res.status).toBe(200);
    expect(h.router.calls).toHaveLength(2);
    expect(h.service.quota(h.store.authenticate(token)!).used).toBe(1);
  });
});

describe('paragraph scene', () => {
  const objects = [{ word: 'desk', focusPhrase: 'at my desk' }];

  it('accepts a scene and passes it to the model', async () => {
    const h = makeHarness([sampleParagraph]);
    const token = await h.install();
    const res = await h.postParagraph(token, {
      requestId: 'request-0021',
      objects,
      scene: { english: 'a home workspace', vietnamese: 'Góc làm việc tại nhà' },
    });
    expect(res.status).toBe(200);
    expect(JSON.stringify(h.router.calls[0]!.messages)).toContain('a home workspace');
  });

  it('still works without a scene', async () => {
    const h = makeHarness([sampleParagraph]);
    const token = await h.install();
    const res = await h.postParagraph(token, { requestId: 'request-0022', objects });
    expect(res.status).toBe(200);
    expect(JSON.stringify(h.router.calls[0]!.messages[1])).not.toContain('Scene of the photo');
  });

  it('refuses an oversized scene', async () => {
    const h = makeHarness([sampleParagraph]);
    const token = await h.install();
    const res = await h.postParagraph(token, {
      requestId: 'request-0023',
      objects,
      scene: { english: 'x'.repeat(200), vietnamese: 'y' },
    });
    expect(res.status).toBe(400);
  });
});
