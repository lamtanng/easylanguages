import { beforeEach, describe, expect, it } from 'vitest';

import { Store } from '../src/store.js';
import { dayKey, nextReset } from '../src/time.js';

const TZ = 'Asia/Ho_Chi_Minh';
const now = new Date('2026-12-15T10:00:00+07:00');
const TTL = 24 * 3_600_000;

describe('day boundaries', () => {
  it('uses the quota timezone, not UTC', () => {
    // 23:30 in Ho Chi Minh is still the 15th; in UTC it is 16:30 the same day,
    // and 00:30 the next local day is already 17:30 UTC on the 15th.
    expect(dayKey(new Date('2026-12-15T23:30:00+07:00'), TZ)).toBe('2026-12-15');
    expect(dayKey(new Date('2026-12-16T00:30:00+07:00'), TZ)).toBe('2026-12-16');
  });

  it('finds the next local midnight', () => {
    expect(nextReset(now, TZ).toISOString()).toBe('2026-12-15T17:00:00.000Z');
    expect(nextReset(new Date('2026-12-15T23:59:30+07:00'), TZ).toISOString()).toBe(
      '2026-12-15T17:00:00.000Z',
    );
  });
});

describe('Store', () => {
  let store: Store;
  beforeEach(() => {
    store = new Store(':memory:');
  });

  const begin = (installId: string, requestId: string, at = now, limit = 2) =>
    store.begin({
      installId,
      requestId,
      kind: 'lesson',
      day: dayKey(at, TZ),
      limit,
      now: at,
      resultTtlMs: TTL,
    });

  it('authenticates only the exact token', () => {
    const { installId, token } = store.createInstall(now);
    expect(store.authenticate(token)).toBe(installId);
    expect(store.authenticate(`${installId}.wrong`)).toBeNull();
    expect(store.authenticate('nodot')).toBeNull();
    expect(store.authenticate('unknown.secret')).toBeNull();
    expect(store.authenticate(`${installId}.`)).toBeNull();
  });

  it('counts only finished lessons, and pending ones hold their place', () => {
    expect(begin('a', 'req-00001').type).toBe('started');
    expect(begin('a', 'req-00002').type).toBe('started');
    // Two running requests already fill a limit of two.
    expect(begin('a', 'req-00003').type).toBe('quota');
    store.finishFailed('a', 'req-00002', 'timeout', {});
    expect(store.usage('a', 'lesson', dayKey(now, TZ))).toBe(0);
    expect(begin('a', 'req-00003').type).toBe('started');
    store.finishOk('a', 'req-00001', '{"x":1}', {});
    expect(store.usage('a', 'lesson', dayKey(now, TZ))).toBe(1);
  });

  it('replays a finished request and refuses a concurrent duplicate', () => {
    expect(begin('a', 'req-00001').type).toBe('started');
    expect(begin('a', 'req-00001').type).toBe('in_progress');
    store.finishOk('a', 'req-00001', '{"x":1}', {});
    expect(begin('a', 'req-00001')).toEqual({ type: 'replay', result: '{"x":1}' });
    // The replay does not use a new slot.
    expect(store.usage('a', 'lesson', dayKey(now, TZ))).toBe(1);
  });

  it('lets a failed request be retried with the same id', () => {
    begin('a', 'req-00001');
    store.finishFailed('a', 'req-00001', 'provider_error', {});
    expect(begin('a', 'req-00001').type).toBe('started');
  });

  it('keeps installs separate and resets on a new day', () => {
    begin('a', 'req-00001', now, 1);
    store.finishOk('a', 'req-00001', '{}', {});
    expect(begin('a', 'req-00002', now, 1).type).toBe('quota');
    expect(begin('b', 'req-00002', now, 1).type).toBe('started');
    const tomorrow = new Date('2026-12-16T00:05:00+07:00');
    expect(begin('a', 'req-00003', tomorrow, 1).type).toBe('started');
  });

  it('frees a request that was left pending by a crash', () => {
    begin('a', 'req-00001');
    const later = new Date(now.getTime() + 3 * 60_000);
    expect(begin('a', 'req-00001', later).type).toBe('started');
  });

  it('stops reserving model calls at the global cap', () => {
    const day = dayKey(now, TZ);
    expect(store.reserveGlobalCall(day, 2)).toBe(true);
    expect(store.reserveGlobalCall(day, 2)).toBe(true);
    expect(store.reserveGlobalCall(day, 2)).toBe(false);
    expect(store.globalCalls(day)).toBe(2);
    expect(store.reserveGlobalCall('2026-12-16', 2)).toBe(true);
  });

  it('cleanup removes old rows only', () => {
    begin('a', 'req-00001');
    store.finishOk('a', 'req-00001', '{}', {});
    store.cleanup(new Date(now.getTime() + 49 * 3_600_000));
    expect(store.usage('a', 'lesson', dayKey(now, TZ))).toBe(0);
  });
});
