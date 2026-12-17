import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { DatabaseSync } from 'node:sqlite';

export type RequestKind = 'lesson' | 'paragraph';

export type BeginResult =
  | { type: 'started' }
  | { type: 'replay'; result: string }
  | { type: 'in_progress' }
  | { type: 'quota'; used: number; limit: number };

export interface UsageMeta {
  model?: string;
  /** Every model that answered during this request, in order (not stored). */
  models?: string[];
  promptTokens?: number;
  completionTokens?: number;
  latencyMs?: number;
  repairs?: number;
}

const sha256 = (value: string): Buffer => createHash('sha256').update(value).digest();

/** A request still marked pending after this long died with its process. */
const STALE_PENDING_MS = 2 * 60_000;

/**
 * Everything the server remembers: installs, one row per generation request
 * (this is also the quota ledger and the idempotency record), and a counter
 * of model calls per day for the global budget cap. No photos are stored.
 */
export class Store {
  private readonly db: DatabaseSync;

  constructor(path: string) {
    if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
    this.db = new DatabaseSync(path);
    this.db.exec(`
      PRAGMA journal_mode = WAL;
      CREATE TABLE IF NOT EXISTS installs (
        id TEXT PRIMARY KEY,
        secret_hash BLOB NOT NULL,
        created_at INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS requests (
        install_id TEXT NOT NULL,
        request_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        day TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('pending', 'done', 'failed')),
        result TEXT,
        error_code TEXT,
        model TEXT,
        prompt_tokens INTEGER,
        completion_tokens INTEGER,
        latency_ms INTEGER,
        repairs INTEGER,
        created_at INTEGER NOT NULL,
        PRIMARY KEY (install_id, request_id)
      );
      CREATE INDEX IF NOT EXISTS requests_quota
        ON requests (install_id, kind, day, status);
      CREATE TABLE IF NOT EXISTS global_calls (
        day TEXT PRIMARY KEY,
        calls INTEGER NOT NULL
      );
    `);
  }

  close(): void {
    this.db.close();
  }

  // ---------------------------------------------------------------- installs

  createInstall(now: Date): { installId: string; token: string } {
    const installId = randomBytes(12).toString('base64url');
    const secret = randomBytes(32).toString('base64url');
    this.db
      .prepare('INSERT INTO installs (id, secret_hash, created_at) VALUES (?, ?, ?)')
      .run(installId, sha256(secret), now.getTime());
    return { installId, token: `${installId}.${secret}` };
  }

  /** Returns the install id for a valid `installId.secret` token, else null. */
  authenticate(token: string): string | null {
    const dot = token.indexOf('.');
    if (dot < 1) return null;
    const installId = token.slice(0, dot);
    const row = this.db
      .prepare('SELECT secret_hash FROM installs WHERE id = ?')
      .get(installId) as { secret_hash: Uint8Array } | undefined;
    if (!row) return null;
    const given = sha256(token.slice(dot + 1));
    const stored = Buffer.from(row.secret_hash);
    return stored.length === given.length && timingSafeEqual(stored, given)
      ? installId
      : null;
  }

  // ---------------------------------------------------------------- requests

  /** Counts finished requests of [kind] for [day]; failures never count. */
  usage(installId: string, kind: RequestKind, day: string): number {
    const row = this.db
      .prepare(
        `SELECT COUNT(*) AS n FROM requests
         WHERE install_id = ? AND kind = ? AND day = ? AND status = 'done'`,
      )
      .get(installId, kind, day) as { n: number };
    return row.n;
  }

  /**
   * Starts a request in one transaction: replays a stored answer, refuses a
   * concurrent duplicate, or enforces the daily quota. Requests that are
   * still running count against the limit, so parallel taps cannot slip
   * extra lessons past it.
   */
  begin(args: {
    installId: string;
    requestId: string;
    kind: RequestKind;
    day: string;
    limit: number;
    now: Date;
    resultTtlMs: number;
  }): BeginResult {
    const { installId, requestId, kind, day, limit, now, resultTtlMs } = args;
    const nowMs = now.getTime();
    this.db.exec('BEGIN IMMEDIATE');
    try {
      this.db
        .prepare(
          `UPDATE requests SET status = 'failed', error_code = 'timeout'
           WHERE status = 'pending' AND created_at < ?`,
        )
        .run(nowMs - STALE_PENDING_MS);
      const existing = this.db
        .prepare(
          `SELECT status, result, created_at FROM requests
           WHERE install_id = ? AND request_id = ?`,
        )
        .get(installId, requestId) as
        | { status: string; result: string | null; created_at: number }
        | undefined;
      if (existing?.status === 'done' && existing.result) {
        if (nowMs - existing.created_at < resultTtlMs) {
          this.db.exec('COMMIT');
          return { type: 'replay', result: existing.result };
        }
      }
      if (existing?.status === 'pending') {
        this.db.exec('COMMIT');
        return { type: 'in_progress' };
      }
      const counted = this.db
        .prepare(
          `SELECT COUNT(*) AS n FROM requests
           WHERE install_id = ? AND kind = ? AND day = ?
             AND status IN ('done', 'pending')
             AND request_id <> ?`,
        )
        .get(installId, kind, day, requestId) as { n: number };
      if (counted.n >= limit) {
        this.db.exec('COMMIT');
        return { type: 'quota', used: counted.n, limit };
      }
      this.db
        .prepare(
          `INSERT INTO requests (install_id, request_id, kind, day, status, created_at)
           VALUES (?, ?, ?, ?, 'pending', ?)
           ON CONFLICT (install_id, request_id) DO UPDATE SET
             kind = excluded.kind, day = excluded.day, status = 'pending',
             result = NULL, error_code = NULL, created_at = excluded.created_at`,
        )
        .run(installId, requestId, kind, day, nowMs);
      this.db.exec('COMMIT');
      return { type: 'started' };
    } catch (error) {
      this.db.exec('ROLLBACK');
      throw error;
    }
  }

  finishOk(installId: string, requestId: string, result: string, meta: UsageMeta): void {
    this.db
      .prepare(
        `UPDATE requests SET status = 'done', result = ?, model = ?,
           prompt_tokens = ?, completion_tokens = ?, latency_ms = ?, repairs = ?
         WHERE install_id = ? AND request_id = ?`,
      )
      .run(
        result,
        meta.model ?? null,
        meta.promptTokens ?? null,
        meta.completionTokens ?? null,
        meta.latencyMs ?? null,
        meta.repairs ?? null,
        installId,
        requestId,
      );
  }

  finishFailed(installId: string, requestId: string, code: string, meta: UsageMeta): void {
    this.db
      .prepare(
        `UPDATE requests SET status = 'failed', error_code = ?, model = ?,
           prompt_tokens = ?, completion_tokens = ?, latency_ms = ?, repairs = ?
         WHERE install_id = ? AND request_id = ?`,
      )
      .run(
        code,
        meta.model ?? null,
        meta.promptTokens ?? null,
        meta.completionTokens ?? null,
        meta.latencyMs ?? null,
        meta.repairs ?? null,
        installId,
        requestId,
      );
  }

  // ------------------------------------------------------------ global budget

  globalCalls(day: string): number {
    const row = this.db
      .prepare('SELECT calls FROM global_calls WHERE day = ?')
      .get(day) as { calls: number } | undefined;
    return row?.calls ?? 0;
  }

  /**
   * Reserves one model call against the daily cap. Returns false (and
   * reserves nothing) once the cap is reached. Failed and repaired calls
   * count too: the cap protects spend, not product lessons.
   */
  reserveGlobalCall(day: string, limit: number): boolean {
    this.db.exec('BEGIN IMMEDIATE');
    try {
      const calls = this.globalCalls(day);
      if (calls >= limit) {
        this.db.exec('COMMIT');
        return false;
      }
      this.db
        .prepare(
          `INSERT INTO global_calls (day, calls) VALUES (?, 1)
           ON CONFLICT (day) DO UPDATE SET calls = calls + 1`,
        )
        .run(day);
      this.db.exec('COMMIT');
      return true;
    } catch (error) {
      this.db.exec('ROLLBACK');
      throw error;
    }
  }

  /** Drops request rows and counters older than two days. */
  cleanup(now: Date): void {
    const cutoff = now.getTime() - 48 * 3_600_000;
    this.db.prepare('DELETE FROM requests WHERE created_at < ?').run(cutoff);
    this.db
      .prepare('DELETE FROM global_calls WHERE day < ?')
      .run(new Date(cutoff).toISOString().slice(0, 10));
  }
}
