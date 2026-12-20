import { KokoroTTS } from 'kokoro-js';
import { writeFileSync, mkdirSync } from 'node:fs';

const outDir = process.argv[2] ?? './tts-out';
mkdirSync(outDir, { recursive: true });

const t0 = performance.now();
const tts = await KokoroTTS.from_pretrained('onnx-community/Kokoro-82M-v1.0-ONNX', {
  dtype: 'q8',
  device: 'cpu',
});
console.log(`model loaded in ${((performance.now() - t0) / 1000).toFixed(1)}s`);

const phrases = ['Could I have a glass of water, please?', 'Where is the nearest train station?'];
for (const voice of ['af_heart', 'am_michael']) {
  for (const [i, text] of phrases.entries()) {
    for (const speed of [1, 0.75]) {
      const t = performance.now();
      const audio = await tts.generate(text, { voice: voice as 'af_heart', speed });
      const ms = performance.now() - t;
      const seconds = audio.audio.length / audio.sampling_rate;
      const file = `${outDir}/${voice}-${i}-${speed}.wav`;
      writeFileSync(file, Buffer.from(audio.toWav()));
      console.log(`${file}: ${seconds.toFixed(1)}s audio in ${(ms / 1000).toFixed(2)}s`);
    }
  }
}
