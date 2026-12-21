import { createHash } from 'node:crypto';
import { Mp3Encoder } from '@breezystack/lamejs';
import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import { join } from 'node:path';

import type { Logger } from './service.js';

export interface Samples {
  samples: Float32Array;
  sampleRate: number;
}

/** Turns text into audio. The real one is Kokoro; tests use a fake. */
export interface Synthesizer {
  synthesize(text: string, speed: number): Promise<Samples>;
}

export type AudioSpeed = 'normal' | 'slow';
export const SPEEDS: Record<AudioSpeed, number> = { normal: 1, slow: 0.75 };
export interface AudioLinks {
  normal: string;
  slow: string;
}

const MODEL_ID = 'onnx-community/Kokoro-82M-v1.0-ONNX';
const KEY = /^[a-f0-9]{32}$/;
/** More waiting jobs than this and new ones are skipped (the app falls back to the device voice). */
const MAX_WAITING = 300;
const WAIT_FOR_JOB_MS = 30_000;

/** Kokoro-82M on the CPU. The model loads on first use, so a server without TTS never pays for it. */
export class KokoroSynthesizer implements Synthesizer {
  private model?: Promise<{ generate(text: string, o: { voice: string; speed: number }): Promise<{ audio: Float32Array; sampling_rate: number }> }>;

  constructor(
    private readonly voice: string,
    private readonly cacheDir?: string,
  ) {}

  private load() {
    this.model ??= (async () => {
      if (this.cacheDir) {
        const { env } = await import('@huggingface/transformers');
        env.cacheDir = this.cacheDir;
      }
      const { KokoroTTS } = await import('kokoro-js');
      return (await KokoroTTS.from_pretrained(MODEL_ID, { dtype: 'q8', device: 'cpu' })) as never;
    })();
    // A failed load must not stick: the next job tries again.
    this.model.catch(() => {
      this.model = undefined;
    });
    return this.model;
  }

  async synthesize(text: string, speed: number): Promise<Samples> {
    const model = await this.load();
    const out = await model.generate(text, { voice: this.voice, speed });
    return { samples: out.audio, sampleRate: out.sampling_rate };
  }
}

/** Constant bit rate of every clip, so the app can tell a clip's length from its size. */
export const MP3_KBPS = 48;

/** Mono MP3 at a fixed 48 kbps: about a tenth of the size of 16-bit WAV, clear for speech. */
export function encodeMp3({ samples, sampleRate }: Samples): Buffer {
  const pcm = new Int16Array(samples.length);
  for (let i = 0; i < samples.length; i++) {
    const s = Math.max(-1, Math.min(1, samples[i]!));
    pcm[i] = Math.round(s < 0 ? s * 0x8000 : s * 0x7fff);
  }
  const encoder = new Mp3Encoder(1, sampleRate, MP3_KBPS);
  const parts: Buffer[] = [];
  for (let i = 0; i < pcm.length; i += 1152) {
    const chunk = encoder.encodeBuffer(pcm.subarray(i, i + 1152));
    if (chunk.length > 0) parts.push(Buffer.from(chunk.buffer, chunk.byteOffset, chunk.length));
  }
  const last = encoder.flush();
  if (last.length > 0) parts.push(Buffer.from(last.buffer, last.byteOffset, last.length));
  return Buffer.concat(parts);
}

export interface AudioDeps {
  synth: Synthesizer;
  dir: string;
  /** Part of every file's name, so changing the voice never serves old audio. */
  voice: string;
  log: Logger;
}

/**
 * Audio for lesson text. Files are named by a hash of (voice, speed, text), so
 * the same phrase is spoken once however many lessons use it. Synthesis runs
 * one job at a time in the background: Kokoro on a CPU is slower than real time.
 * A text the app asks for while it is still waiting jumps the queue.
 */
export class AudioService {
  private readonly pending = new Map<string, Promise<void>>();
  private readonly queue: Job[] = [];
  private running = false;
  private ready?: Promise<unknown>;

  constructor(private readonly deps: AudioDeps) {}

  key(text: string, speed: AudioSpeed): string {
    return createHash('sha256')
      .update(`${this.deps.voice}\n${speed}\n${text}`)
      .digest('hex')
      .slice(0, 32);
  }

  /** Links for one text; starts producing the audio unless it exists or is already queued. */
  request(text: string): AudioLinks {
    return this.requestAll([text])[text]!;
  }

  /**
   * Links for several texts, in the order they matter. Every normal-speed
   * recording is queued before any slow one, so the speed people use most is
   * ready first.
   */
  requestAll(texts: string[]): Record<string, AudioLinks> {
    const links: Record<string, AudioLinks> = {};
    for (const speed of ['normal', 'slow'] as const) {
      for (const text of texts) {
        const key = this.key(text, speed);
        (links[text] ??= {} as AudioLinks)[speed] = `/v1/audio/${key}`;
        this.enqueue(key, text, speed);
      }
    }
    return links;
  }

  /**
   * The MP3 for a key; waits for a job that is already queued, and moves it to
   * the front of the queue first, since someone is waiting for it now. Null if
   * there is none.
   */
  async read(key: string): Promise<Buffer | null> {
    if (!KEY.test(key)) return null;
    const pending = this.pending.get(key);
    if (pending) {
      this.promote(key);
      await Promise.race([pending, new Promise((r) => setTimeout(r, WAIT_FOR_JOB_MS).unref())]);
    }
    return readFile(this.path(key)).catch(() => null);
  }

  /**
   * Resolves when the recordings of these texts are made (or after [timeoutMs],
   * whichever is first), so a lesson can wait for the audio people tap first.
   */
  async whenSpoken(texts: string[], speed: AudioSpeed, timeoutMs: number): Promise<void> {
    const jobs = texts.flatMap((text) => this.pending.get(this.key(text, speed)) ?? []);
    if (jobs.length === 0) return;
    await Promise.race([Promise.allSettled(jobs), new Promise((r) => setTimeout(r, timeoutMs).unref())]);
  }

  /** Resolves when every queued job has finished (for tests and shutdown). */
  async idle(): Promise<void> {
    while (this.pending.size > 0) await Promise.allSettled([...this.pending.values()]);
  }

  private path(key: string): string {
    return join(this.deps.dir, `${key}.mp3`);
  }

  private promote(key: string): void {
    const at = this.queue.findIndex((job) => job.key === key);
    if (at > 0) this.queue.unshift(...this.queue.splice(at, 1));
  }

  private enqueue(key: string, text: string, speed: AudioSpeed): void {
    if (this.pending.has(key) || this.pending.size >= MAX_WAITING) return;
    const done = new Promise<void>((resolve) => this.queue.push({ key, text, speed, resolve }));
    this.pending.set(key, done);
    void this.work();
  }

  /** One worker, so Kokoro never runs two syntheses at once. */
  private async work(): Promise<void> {
    if (this.running) return;
    this.running = true;
    try {
      for (let job = this.queue.shift(); job; job = this.queue.shift()) {
        try {
          await this.make(job);
        } finally {
          this.pending.delete(job.key);
          job.resolve();
        }
      }
    } finally {
      this.running = false;
    }
  }

  private async make({ key, text, speed }: Job): Promise<void> {
    if (await readFile(this.path(key)).then(() => true, () => false)) return;
    const started = Date.now();
    try {
      this.ready ??= mkdir(this.deps.dir, { recursive: true });
      await this.ready;
      const audio = await this.deps.synth.synthesize(text, SPEEDS[speed]);
      const tmp = `${this.path(key)}.${process.pid}.tmp`;
      await writeFile(tmp, encodeMp3(audio));
      await rename(tmp, this.path(key));
      this.deps.log('tts_done', { speed, ms: Date.now() - started, chars: text.length });
    } catch (error) {
      this.deps.log('tts_failed', { speed, name: error instanceof Error ? error.name : 'unknown' });
    }
  }
}

interface Job {
  key: string;
  text: string;
  speed: AudioSpeed;
  resolve: () => void;
}
