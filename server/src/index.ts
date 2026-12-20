import { serve } from '@hono/node-server';

import { createApp } from './app.js';
import { loadConfig } from './config.js';
import { HttpRouterClient } from './router-client.js';
import { LessonService, type Logger } from './service.js';
import { Store } from './store.js';
import { AudioService, KokoroSynthesizer } from './tts.js';

// One JSON line per event. Photos, lesson text and tokens are never logged.
const log: Logger = (event, fields = {}) => {
  console.log(JSON.stringify({ t: new Date().toISOString(), event, ...fields }));
};

const config = loadConfig();
const clock = () => new Date();
const store = new Store(config.dbPath);
const service = new LessonService({
  config,
  store,
  router: new HttpRouterClient(config.routerBaseUrl, config.routerApiKey),
  clock,
  log,
});
const audio = config.ttsEnabled
  ? new AudioService({
      synth: new KokoroSynthesizer(config.ttsVoice, config.modelCacheDir),
      dir: config.audioDir,
      voice: config.ttsVoice,
      log,
    })
  : undefined;
const app = createApp({ config, store, service, clock, log, audio });

const server = serve({ fetch: app.fetch, port: config.port }, (info) => {
  log('listening', { port: info.port });
});

const cleanup = setInterval(() => store.cleanup(clock()), 3_600_000);
cleanup.unref();

function shutdown(): void {
  log('shutting_down');
  clearInterval(cleanup);
  server.close(() => {
    store.close();
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10_000).unref();
}
process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);
