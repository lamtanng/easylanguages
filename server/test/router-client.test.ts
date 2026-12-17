import { createServer, type IncomingMessage, type Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import { afterEach, describe, expect, it } from 'vitest';

import {
  HttpRouterClient,
  RouterError,
  extractJson,
  type CompletionRequest,
} from '../src/router-client.js';

interface Seen {
  url: string;
  auth: string | undefined;
  body: Record<string, unknown>;
}

let server: Server | undefined;
afterEach(() => new Promise<void>((done) => (server ? server.close(() => done()) : done())));

async function listen(
  handler: (seen: Seen, respond: (status: number, body: unknown, delayMs?: number) => void) => void,
): Promise<{ url: string; seen: Seen[] }> {
  const seen: Seen[] = [];
  server = createServer((req: IncomingMessage, res) => {
    let raw = '';
    req.on('data', (c) => (raw += c));
    req.on('end', () => {
      const entry: Seen = {
        url: req.url ?? '',
        auth: req.headers.authorization,
        body: JSON.parse(raw) as Record<string, unknown>,
      };
      seen.push(entry);
      handler(entry, (status, body, delayMs = 0) =>
        setTimeout(() => {
          res.writeHead(status, { 'content-type': 'application/json' });
          res.end(JSON.stringify(body));
        }, delayMs),
      );
    });
  });
  await new Promise<void>((ok) => server!.listen(0, '127.0.0.1', ok));
  return { url: `http://127.0.0.1:${(server.address() as AddressInfo).port}/v1`, seen };
}

const ok = (text: string) => ({
  model: 'real-model',
  choices: [{ message: { content: text } }],
  usage: { prompt_tokens: 11, completion_tokens: 7 },
});

const request = (overrides: Partial<CompletionRequest> = {}): CompletionRequest => ({
  model: 'vision-combo',
  messages: [{ role: 'user', content: 'hi' }],
  schemaName: 'lesson',
  schema: { type: 'object' },
  signal: AbortSignal.timeout(2000),
  ...overrides,
});

describe('HttpRouterClient', () => {
  it('posts an OpenAI-style request and reads text, model and usage', async () => {
    const { url, seen } = await listen((_, respond) => respond(200, ok('{"a":1}')));
    const result = await new HttpRouterClient(url, 'secret').complete(request());
    expect(result).toEqual({
      text: '{"a":1}',
      model: 'real-model',
      promptTokens: 11,
      completionTokens: 7,
    });
    expect(seen[0]?.url).toBe('/v1/chat/completions');
    expect(seen[0]?.auth).toBe('Bearer secret');
    expect(seen[0]?.body.model).toBe('vision-combo');
    expect(seen[0]?.body.response_format).toMatchObject({
      type: 'json_schema',
      json_schema: { name: 'lesson', strict: true },
    });
  });

  it('falls back to prompt-only JSON once the router rejects response_format', async () => {
    const { url, seen } = await listen((s, respond) =>
      s.body.response_format
        ? respond(400, { error: 'response_format not supported' })
        : respond(200, ok('{"a":1}')),
    );
    const client = new HttpRouterClient(url, 'k');
    expect((await client.complete(request())).text).toBe('{"a":1}');
    expect(seen).toHaveLength(2);
    expect(seen[1]?.body.response_format).toBeUndefined();
    const last = (seen[1]?.body.messages as { content: string }[]).at(-1)?.content;
    expect(last).toContain('JSON Schema');
    // Later calls skip the structured attempt entirely.
    await client.complete(request());
    expect(seen).toHaveLength(3);
    expect(seen[2]?.body.response_format).toBeUndefined();
  });

  it('turns HTTP errors and bad bodies into RouterError', async () => {
    const down = await listen((_, respond) => respond(503, { error: 'busy' }));
    await expect(new HttpRouterClient(down.url, 'k').complete(request())).rejects.toMatchObject({
      kind: 'upstream',
    });
    await new Promise<void>((done) => server!.close(() => done()));
    server = undefined;

    const empty = await listen((_, respond) => respond(200, { choices: [] }));
    await expect(new HttpRouterClient(empty.url, 'k').complete(request())).rejects.toMatchObject({
      kind: 'bad_response',
    });
  });

  describe('retry hint', () => {
    async function failWith(status: number, body: unknown, headers: Record<string, string> = {}) {
      const received: unknown[] = [];
      const fetchImpl = (async () =>
        new Response(JSON.stringify(body), { status, headers })) as unknown as typeof fetch;
      try {
        await new HttpRouterClient('http://router.test/v1', 'k', fetchImpl).complete(request());
      } catch (error) {
        received.push(error);
      }
      return received[0] as RouterError;
    }

    it('reads the wait from a provider message', async () => {
      const quota = {
        error: { message: '[gemini/m] [429]: You exceeded your current quota (reset after 2m 8s)' },
      };
      expect((await failWith(503, quota)).retryAfterMs).toBe(128_000);
      expect((await failWith(503, { error: { message: 'reset after 10s' } })).retryAfterMs).toBe(10_000);
      expect((await failWith(503, { error: { message: 'reset after 1h 2m' } })).retryAfterMs).toBe(3_720_000);
    });

    it('reads a Retry-After header in seconds', async () => {
      expect((await failWith(429, {}, { 'retry-after': '7' })).retryAfterMs).toBe(7000);
    });

    it('has no hint when there is none, and never puts the body in the message', async () => {
      const error = await failWith(503, { error: { message: 'prompt text: my secret photo notes' } });
      expect(error.retryAfterMs).toBeUndefined();
      expect(error.message).toBe('Router answered HTTP 503.');
    });
  });

  it('reports a timeout when the router is too slow', async () => {
    const { url } = await listen((_, respond) => respond(200, ok('{}'), 500));
    const error = await new HttpRouterClient(url, 'k')
      .complete(request({ signal: AbortSignal.timeout(80) }))
      .catch((e: unknown) => e);
    expect(error).toBeInstanceOf(RouterError);
    expect((error as RouterError).kind).toBe('timeout');
  });

  it('reports an unreachable router as upstream', async () => {
    const error = await new HttpRouterClient('http://127.0.0.1:1/v1', 'k')
      .complete(request())
      .catch((e: unknown) => e);
    expect((error as RouterError).kind).toBe('upstream');
  });
});

describe('extractJson', () => {
  it('handles fences and surrounding prose', () => {
    expect(extractJson('{"a":1}')).toEqual({ a: 1 });
    expect(extractJson('```json\n{"a":1}\n```')).toEqual({ a: 1 });
    expect(extractJson('Here you go:\n{"a":1}\nHope it helps')).toEqual({ a: 1 });
    expect(() => extractJson('no json here')).toThrow();
  });
});
