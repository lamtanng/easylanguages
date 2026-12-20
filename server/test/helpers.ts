import sharp from 'sharp';
import { createApp } from '../src/app.js';
import type { Config } from '../src/config.js';
import {
  RouterError,
  type CompletionRequest,
  type CompletionResult,
  type RouterClient,
} from '../src/router-client.js';
import type { ModelLesson } from '../src/schema.js';
import { LessonService } from '../src/service.js';
import { Store } from '../src/store.js';
import type { AudioService } from '../src/tts.js';

export const testConfig: Config = {
  port: 0,
  routerBaseUrl: 'http://router.test/v1',
  routerApiKey: 'test-key',
  visionModel: 'vision-combo',
  textModel: 'text-combo',
  dbPath: ':memory:',
  lessonsPerDay: 3,
  paragraphsPerDay: 2,
  quotaTimezone: 'Asia/Ho_Chi_Minh',
  dailyGlobalLimit: 100,
  maxObjects: 5,
  maxImageBytes: 100_000,
  requestTimeoutMs: 5_000,
  resultTtlMs: 24 * 3_600_000,
  trustProxy: false,
  logValidationDetails: false,
  testPage: false,
  visionFallbackModels: [],
  ttsEnabled: false,
  ttsVoice: 'af_heart',
  audioDir: './data/test-audio',
};

export const sampleModelLesson: ModelLesson = {
  objects: [
    {
      word: 'desk',
      wordMeaning: 'bàn làm việc',
      wordIpa: '/desk/',
      point: { x: 500, y: 770 },
      phrases: [
        { english: 'at my desk', meaning: 'ở bàn làm việc của tôi', ipa: '/æt maɪ desk/', focus: true },
        { english: 'work at a desk', meaning: 'làm việc ở bàn', ipa: '/wɜːrk æt ə desk/', focus: false },
      ],
    },
    {
      word: 'laptop',
      wordMeaning: 'máy tính xách tay',
      wordIpa: '/ˈlæptɑːp/',
      point: { x: 460, y: 430 },
      phrases: [
        { english: 'use my laptop', meaning: 'dùng máy tính xách tay của tôi', ipa: '/juːz maɪ ˈlæptɑːp/', focus: true },
        { english: 'open my laptop', meaning: 'mở máy tính xách tay của tôi', ipa: '/ˈoʊpən maɪ ˈlæptɑːp/', focus: false },
      ],
    },
    {
      word: 'cup',
      wordMeaning: 'tách',
      wordIpa: '/kʌp/',
      point: { x: 780, y: 470 },
      phrases: [
        { english: 'a cup of tea', meaning: 'một tách trà', ipa: '/ə kʌp əv tiː/', focus: true },
        { english: 'drink a cup of tea', meaning: 'uống một tách trà', ipa: '/drɪŋk ə kʌp əv tiː/', focus: false },
      ],
    },
  ],
  paragraph: {
    sentences: [
      { english: 'I sit at my desk in the morning.', vietnamese: 'Buổi sáng, tôi ngồi ở bàn làm việc.', ipa: '/aɪ sɪt æt maɪ desk ɪn ðə ˈmɔːrnɪŋ/' },
      { english: 'I use my laptop to check my emails.', vietnamese: 'Tôi dùng máy tính để kiểm tra email.', ipa: '/aɪ juːz maɪ ˈlæptɑːp tuː tʃek maɪ ˈiːmeɪlz/' },
      { english: 'I drink a cup of tea before I start working.', vietnamese: 'Tôi uống một tách trà trước khi làm việc.', ipa: '/aɪ drɪŋk ə kʌp əv tiː bɪˈfɔːr aɪ stɑːrt ˈwɜːrkɪŋ/' },
    ],
  },
};

export const sampleParagraph = sampleModelLesson.paragraph;

type Step = string | object | RouterError | ((req: CompletionRequest) => Promise<CompletionResult>);

/** Scripted router: each call takes the next step; the last one repeats. */
export class FakeRouter implements RouterClient {
  readonly calls: CompletionRequest[] = [];
  private index = 0;

  constructor(private readonly steps: Step[]) {}

  async complete(request: CompletionRequest): Promise<CompletionResult> {
    this.calls.push(request);
    const step = this.steps[Math.min(this.index++, this.steps.length - 1)];
    if (step instanceof RouterError) throw step;
    if (typeof step === 'function') return step(request);
    const text = typeof step === 'string' ? step : JSON.stringify(step);
    return { text, model: 'fake-model', promptTokens: 100, completionTokens: 50 };
  }
}

export interface Harness {
  app: ReturnType<typeof createApp>;
  store: Store;
  router: FakeRouter;
  service: LessonService;
  setNow(date: Date): void;
  install(): Promise<string>;
  postLesson(token: string, requestId: string, image?: Uint8Array): Promise<Response>;
  postParagraph(token: string, body: unknown): Promise<Response>;
}

/** A small real JPEG: the server decodes uploads, so a made-up one would be refused. */
const BASE_JPEG: Buffer = await sharp({
  create: { width: 16, height: 12, channels: 3, background: { r: 200, g: 100, b: 50 } },
})
  .jpeg()
  .toBuffer();

/** A real JPEG with extra segments (EXIF, comments...) placed right after the start marker. */
export function jpeg(extraSegments: Uint8Array[] = []): Buffer {
  return Buffer.concat([BASE_JPEG.subarray(0, 2), ...extraSegments, BASE_JPEG.subarray(2)]);
}

export function exifSegment(): Buffer {
  const payload = Buffer.from('Exif\0\0GPS-LATITUDE-10.77-LONGITUDE-106.69');
  const length = Buffer.alloc(2);
  length.writeUInt16BE(payload.length + 2);
  return Buffer.concat([Buffer.from([0xff, 0xe1]), length, payload]);
}

export function makeHarness(
  steps: Step[],
  overrides: Partial<Config> = {},
  start = new Date('2026-12-15T10:00:00+07:00'),
  audio?: AudioService,
): Harness {
  let now = start;
  const clock = () => now;
  const config = { ...testConfig, ...overrides };
  const store = new Store(':memory:');
  const router = new FakeRouter(steps);
  const log = () => undefined;
  const service = new LessonService({ config, store, router, clock, log });
  const app = createApp({ config, store, service, clock, log, audio });

  const harness: Harness = {
    app,
    store,
    router,
    service,
    setNow: (d) => {
      now = d;
    },
    async install() {
      const res = await app.request('/v1/installs', { method: 'POST' });
      return ((await res.json()) as { token: string }).token;
    },
    postLesson(token, requestId, image = jpeg()) {
      const form = new FormData();
      form.append('requestId', requestId);
      form.append('image', new Blob([image as unknown as BlobPart], { type: 'image/jpeg' }), 'photo.jpg');
      return Promise.resolve(
        app.request('/v1/lessons', {
          method: 'POST',
          headers: { authorization: `Bearer ${token}` },
          body: form,
        }),
      );
    },
    postParagraph(token, body) {
      return Promise.resolve(
        app.request('/v1/lessons/paragraph', {
          method: 'POST',
          headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
          body: JSON.stringify(body),
        }),
      );
    },
  };
  return harness;
}
