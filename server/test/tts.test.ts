import { mkdtempSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';

import { encodeMp3, AudioService, type Synthesizer } from '../src/tts.js';
import { makeHarness, sampleModelLesson, sampleParagraph, testConfig } from './helpers.js';

const dirs: string[] = [];
afterEach(() => {
  for (const d of dirs.splice(0)) rmSync(d, { recursive: true, force: true });
});

class FakeSynth implements Synthesizer {
  readonly calls: { text: string; speed: number }[] = [];
  fail = false;
  async synthesize(text: string, speed: number) {
    this.calls.push({ text, speed });
    if (this.fail) throw new Error('boom');
    return { samples: new Float32Array([0, 0.5, -0.5, 1]), sampleRate: 24000 };
  }
}

function audioService(synth = new FakeSynth()) {
  const dir = mkdtempSync(join(tmpdir(), 'tts-'));
  dirs.push(dir);
  const logs: string[] = [];
  const audio = new AudioService({ synth, dir, voice: 'af_heart', log: (e) => logs.push(e) });
  return { audio, synth, dir, logs };
}

describe('encodeMp3', () => {
  it('writes a mono MP3 at the fixed bit rate, far smaller than the WAV', () => {
    const rate = 24000;
    const samples = Float32Array.from({ length: rate }, (_, i) => Math.sin((i / rate) * 2 * Math.PI * 440) * 0.5);
    const mp3 = encodeMp3({ samples, sampleRate: rate });
    // An MP3 frame starts with 11 set bits.
    expect(mp3[0]).toBe(0xff);
    expect(mp3[1]! & 0xe0).toBe(0xe0);
    // One second at 48 kbps is about 6 000 bytes (the WAV would be 48 000).
    expect(mp3.length).toBeGreaterThan(5000);
    expect(mp3.length).toBeLessThan(8000);
  });
});

describe('AudioService', () => {
  it('makes every normal-speed clip before any slow one', async () => {
    const { audio, synth } = audioService();
    audio.requestAll(['one', 'two', 'three']);
    await audio.idle();
    expect(synth.calls.map((c) => c.speed)).toEqual([1, 1, 1, 0.75, 0.75, 0.75]);
    expect(synth.calls.slice(0, 3).map((c) => c.text)).toEqual(['one', 'two', 'three']);
  });

  it('a clip someone is waiting for jumps the queue', async () => {
    const { audio, synth } = audioService();
    const links = audio.requestAll(['one', 'two', 'three', 'four']);
    // 'four' is last in line; asking for it now moves it up front.
    const waiting = audio.read(links.four!.normal.split('/').pop()!);
    await audio.idle();
    expect(await waiting).not.toBeNull();
    // 'one' was already being made; 'four' came right after it, before 'two'.
    expect(synth.calls.slice(0, 3).map((c) => c.text)).toEqual(['one', 'four', 'two']);
  });

  it('makes both speeds once per text and reuses the files', async () => {
    const { audio, synth, dir } = audioService();
    const links = audio.request('a cup of tea');
    expect(links.normal).toMatch(/^\/v1\/audio\/[a-f0-9]{32}$/);
    expect(links.slow).not.toBe(links.normal);
    audio.request('a cup of tea'); // while queued
    await audio.idle();
    expect(synth.calls.map((c) => c.speed)).toEqual([1, 0.75]);
    expect(readdirSync(dir)).toHaveLength(2);
    audio.request('a cup of tea'); // after done
    await audio.idle();
    expect(synth.calls).toHaveLength(2);
  });

  it('serves a finished file, and waits for one that is being made', async () => {
    const { audio } = audioService();
    const { normal } = audio.request('hello');
    const key = normal.split('/').pop()!;
    expect((await audio.read(key))?.[0]).toBe(0xff); // an MP3 frame
    expect(await audio.read('0'.repeat(32))).toBeNull();
    expect(await audio.read('../../etc/passwd')).toBeNull();
  });

  it('keeps going after a failed job and does not cache the failure', async () => {
    const synth = new FakeSynth();
    synth.fail = true;
    const { audio, logs } = audioService(synth);
    const { normal } = audio.request('hello');
    await audio.idle();
    expect(await audio.read(normal.split('/').pop()!)).toBeNull();
    expect(logs).toContain('tts_failed');
    synth.fail = false;
    audio.request('hello');
    await audio.idle();
    expect(await audio.read(normal.split('/').pop()!)).not.toBeNull();
  });
});

describe('audio over HTTP', () => {
  it('adds audio links to a lesson and serves them behind the token', async () => {
    const { audio, synth } = audioService();
    const h = makeHarness([sampleModelLesson], { ttsEnabled: true }, undefined, audio);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0001');
    const body = (await res.json()) as { audio: Record<string, { normal: string; slow: string }> };
    expect(Object.keys(body.audio)).toContain('at my desk');
    expect(Object.keys(body.audio)).toContain('I sit at my desk in the morning.');
    // Focus phrases are made before the rest.
    await audio.idle();
    expect(synth.calls[0]!.text).toBe('at my desk');

    const url = body.audio['at my desk']!.normal;
    expect((await h.app.request(url)).status).toBe(401);
    const ok = await h.app.request(url, { headers: { authorization: `Bearer ${token}` } });
    expect(ok.status).toBe(200);
    expect(ok.headers.get('content-type')).toBe('audio/mpeg');
    expect(ok.headers.get('cache-control')).toContain('immutable');
    const missing = await h.app.request(`/v1/audio/${'a'.repeat(32)}`, {
      headers: { authorization: `Bearer ${token}` },
    });
    expect(missing.status).toBe(404);
  });

  it('a new lesson is returned once its main phrases are spoken', async () => {
    const { audio, synth, dir } = audioService();
    const h = makeHarness([sampleModelLesson], { ttsEnabled: true }, undefined, audio);
    const token = await h.install();
    const res = await h.postLesson(token, 'request-0010');
    const body = (await res.json()) as { lesson: { objects: { phrases: { english: string; focus: boolean }[] }[] } };
    const focus = body.lesson.objects.flatMap((o) => o.phrases.filter((p) => p.focus).map((p) => p.english));
    // No waiting for the queue to empty: these files exist already.
    const made = readdirSync(dir).filter((f) => f.endsWith('.mp3')).length;
    expect(made).toBeGreaterThanOrEqual(focus.length);
    expect(synth.calls.slice(0, focus.length).map((c) => c.text)).toEqual(focus);
    await audio.idle();
  });

  it('finds audio by its text, at either speed, without making any', async () => {
    const { audio, synth } = audioService();
    const h = makeHarness([sampleModelLesson], { ttsEnabled: true }, undefined, audio);
    const token = await h.install();
    await h.postLesson(token, 'request-0004');
    await audio.idle();
    const calls = synth.calls.length;
    const get = (query: string) =>
      h.app.request(`/v1/audio?${query}`, { headers: { authorization: `Bearer ${token}` } });

    const normal = await get(new URLSearchParams({ text: 'at my desk' }).toString());
    expect(normal.status).toBe(200);
    const slow = await get(new URLSearchParams({ text: 'at my desk', speed: 'slow' }).toString());
    expect(slow.status).toBe(200);
    expect(Buffer.from(await slow.arrayBuffer()).equals(Buffer.from(await normal.arrayBuffer()))).toBe(true); // same fake samples

    expect((await get(new URLSearchParams({ text: 'never in a lesson' }).toString())).status).toBe(404);
    expect((await get('text=')).status).toBe(400);
    expect((await get(new URLSearchParams({ text: 'x'.repeat(301) }).toString())).status).toBe(400);
    expect((await h.app.request('/v1/audio?text=hello')).status).toBe(401);
    await audio.idle();
    expect(synth.calls).toHaveLength(calls); // looking up never synthesizes
  });

  it('adds audio links to a regenerated paragraph', async () => {
    const { audio } = audioService();
    const h = makeHarness([sampleParagraph], {}, undefined, audio);
    const token = await h.install();
    const res = await h.postParagraph(token, {
      requestId: 'request-0002',
      objects: [
        { word: 'desk', focusPhrase: 'at my desk' },
        { word: 'laptop', focusPhrase: 'use my laptop' },
        { word: 'cup', focusPhrase: 'a cup of tea' },
      ],
    });
    const body = (await res.json()) as { audio?: Record<string, unknown> };
    expect(Object.keys(body.audio ?? {})).toHaveLength(3);
    await audio.idle();
  });

  it('leaves the response alone, and has no audio route, when TTS is off', async () => {
    const h = makeHarness([sampleModelLesson]);
    const token = await h.install();
    const body = (await (await h.postLesson(token, 'request-0003')).json()) as Record<string, unknown>;
    expect(body).not.toHaveProperty('audio');
    const res = await h.app.request(`/v1/audio/${'a'.repeat(32)}`, {
      headers: { authorization: `Bearer ${token}` },
    });
    expect(res.status).toBe(404);
    expect(testConfig.ttsEnabled).toBe(false);
  });
});
