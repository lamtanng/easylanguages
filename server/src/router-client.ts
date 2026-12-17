export type ContentPart =
  | { type: 'text'; text: string }
  | { type: 'image_url'; image_url: { url: string } };

export interface ChatMessage {
  role: 'system' | 'user' | 'assistant';
  content: string | ContentPart[];
}

export interface CompletionRequest {
  model: string;
  messages: ChatMessage[];
  schemaName: string;
  schema: object;
  signal: AbortSignal;
  /** Extra fields for the request body, e.g. { reasoning_effort: "low" }. */
  extra?: Record<string, unknown>;
}

export interface CompletionResult {
  text: string;
  /** The model that really answered; a router may rotate between models. */
  model?: string;
  promptTokens?: number;
  completionTokens?: number;
}

export type RouterErrorKind = 'timeout' | 'upstream' | 'bad_response';

export class RouterError extends Error {
  constructor(
    readonly kind: RouterErrorKind,
    message: string,
    /** How long the provider asked callers to wait (a quota or rate limit). */
    readonly retryAfterMs?: number,
  ) {
    super(message);
  }
}

export interface RouterClient {
  complete(request: CompletionRequest): Promise<CompletionResult>;
}

/** Talks to an OpenAI-compatible /chat/completions endpoint (9Router). */
export class HttpRouterClient implements RouterClient {
  // Some routed models reject response_format. After the first such answer
  // the client asks for JSON in the prompt only, and parses the text itself.
  private structured = true;

  constructor(
    private readonly baseUrl: string,
    private readonly apiKey: string,
    private readonly fetchImpl: typeof fetch = fetch,
  ) {}

  async complete(request: CompletionRequest): Promise<CompletionResult> {
    if (this.structured) {
      const first = await this.send(request, true);
      if (first.ok) return first.value;
      if (first.status !== 400 && first.status !== 422) throw first.error;
      this.structured = false;
    }
    const second = await this.send(request, false);
    if (second.ok) return second.value;
    throw second.error;
  }

  private async send(
    request: CompletionRequest,
    structured: boolean,
  ): Promise<
    | { ok: true; value: CompletionResult }
    | { ok: false; status: number; error: RouterError }
  > {
    const body: Record<string, unknown> = {
      model: request.model,
      messages: request.messages,
      temperature: 0.2,
      // Some routers stream by default; the answer is parsed as one JSON body.
      stream: false,
      ...request.extra,
    };
    if (structured) {
      body.response_format = {
        type: 'json_schema',
        json_schema: { name: request.schemaName, strict: true, schema: request.schema },
      };
    } else {
      // Without a schema the model needs the shape spelled out.
      body.messages = [
        ...request.messages,
        {
          role: 'user',
          content:
            'Reply with one JSON object only, no prose and no code fences, ' +
            `matching this JSON Schema: ${JSON.stringify(request.schema)}`,
        },
      ];
    }
    let response: Response;
    try {
      response = await this.fetchImpl(`${this.baseUrl}/chat/completions`, {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          authorization: `Bearer ${this.apiKey}`,
        },
        body: JSON.stringify(body),
        signal: request.signal,
      });
    } catch (error) {
      if (request.signal.aborted) {
        return fail(0, new RouterError('timeout', 'The router did not answer in time.'));
      }
      return fail(0, new RouterError('upstream', `Router unreachable: ${describe(error)}`));
    }
    if (!response.ok) {
      // The body is never logged (it can echo prompt content); only a wait
      // hint is read from it.
      const retryAfterMs = await readRetryHint(response);
      return fail(
        response.status,
        new RouterError('upstream', `Router answered HTTP ${response.status}.`, retryAfterMs),
      );
    }
    let payload: unknown;
    try {
      payload = await response.json();
    } catch (error) {
      if (request.signal.aborted) {
        return fail(0, new RouterError('timeout', 'The router did not answer in time.'));
      }
      // Say what arrived, never its content (it can echo prompt content).
      const type = response.headers.get('content-type') ?? 'unknown';
      return fail(
        200,
        new RouterError('bad_response', `The router sent invalid JSON (content-type: ${type}).`),
      );
    }
    const parsed = readCompletion(payload);
    return parsed
      ? { ok: true, value: parsed }
      : fail(200, new RouterError('bad_response', 'The router answer had no message text.'));
  }
}

const fail = (status: number, error: RouterError) => ({ ok: false as const, status, error });
const UNIT_MS: Record<string, number> = { h: 3_600_000, m: 60_000, s: 1000 };

/**
 * How long to wait before calling again, from a Retry-After header (seconds)
 * or a provider message such as "reset after 2m 8s". Nothing else is taken
 * from the body.
 */
async function readRetryHint(response: Response): Promise<number | undefined> {
  const header = Number(response.headers.get('retry-after'));
  if (Number.isFinite(header) && header > 0) return Math.round(header * 1000);
  try {
    const text = (await response.text()).slice(0, 4000);
    const phrase = /reset after ((?:\d+\s*[hms]\s*)+)/i.exec(text)?.[1];
    if (!phrase) return undefined;
    let total = 0;
    for (const [, n, unit] of phrase.matchAll(/(\d+)\s*([hms])/gi)) {
      total += Number(n) * UNIT_MS[unit!.toLowerCase()]!;
    }
    return total > 0 ? total : undefined;
  } catch {
    return undefined;
  }
}

const describe = (e: unknown): string => (e instanceof Error ? e.message : String(e));

function readCompletion(payload: unknown): CompletionResult | null {
  if (typeof payload !== 'object' || payload === null) return null;
  const p = payload as {
    model?: unknown;
    choices?: { message?: { content?: unknown } }[];
    usage?: { prompt_tokens?: unknown; completion_tokens?: unknown };
  };
  const content = p.choices?.[0]?.message?.content;
  const text =
    typeof content === 'string'
      ? content
      : Array.isArray(content)
        ? content
            .map((part) => (typeof part?.text === 'string' ? part.text : ''))
            .join('')
        : null;
  if (!text) return null;
  return {
    text,
    model: typeof p.model === 'string' ? p.model : undefined,
    promptTokens: typeof p.usage?.prompt_tokens === 'number' ? p.usage.prompt_tokens : undefined,
    completionTokens:
      typeof p.usage?.completion_tokens === 'number' ? p.usage.completion_tokens : undefined,
  };
}

/** Models sometimes wrap JSON in ``` fences or add a sentence around it. */
export function extractJson(text: string): unknown {
  const trimmed = text.trim();
  const fenced = /^```(?:json)?\s*([\s\S]*?)\s*```$/i.exec(trimmed);
  const candidate = fenced?.[1] ?? trimmed;
  try {
    return JSON.parse(candidate);
  } catch {
    const start = candidate.indexOf('{');
    const end = candidate.lastIndexOf('}');
    if (start >= 0 && end > start) {
      return JSON.parse(candidate.slice(start, end + 1));
    }
    throw new SyntaxError('No JSON object in model answer.');
  }
}
