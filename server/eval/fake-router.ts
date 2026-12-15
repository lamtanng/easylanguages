// A stand-in for 9Router so the server can be tried without any real model.
// It answers every chat completion with the sample lesson or paragraph.
// Usage: npm run fake-router   (listens on http://127.0.0.1:20128/v1)
import { createServer } from 'node:http';

import { sampleModelLesson } from '../test/helpers.js';

const port = Number(process.env.FAKE_ROUTER_PORT ?? 20128);

createServer((req, res) => {
  let raw = '';
  req.on('data', (chunk) => (raw += chunk));
  req.on('end', () => {
    const body = JSON.parse(raw || '{}') as { messages?: { content: unknown }[] };
    const wantsImage = JSON.stringify(body.messages ?? []).includes('image_url');
    const answer = wantsImage ? sampleModelLesson : sampleModelLesson.paragraph;
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(
      JSON.stringify({
        model: 'fake-router-model',
        choices: [{ message: { content: JSON.stringify(answer) } }],
        usage: { prompt_tokens: 0, completion_tokens: 0 },
      }),
    );
  });
}).listen(port, '127.0.0.1', () => {
  console.log(`fake router on http://127.0.0.1:${port}/v1`);
});
