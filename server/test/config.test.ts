import { describe, expect, it } from 'vitest';
import { loadConfig } from '../src/config.js';

const base = {
  ROUTER_BASE_URL: 'http://localhost:20128/v1/',
  ROUTER_API_KEY: 'k',
  VISION_MODEL: 'vision',
};

describe('loadConfig', () => {
  it('has no extra body unless one is given', () => {
    expect(loadConfig(base).visionExtraBody).toBeUndefined();
    expect(loadConfig({ ...base, VISION_EXTRA_BODY: '  ' }).visionExtraBody).toBeUndefined();
  });

  it('reads VISION_EXTRA_BODY as a JSON object', () => {
    const config = loadConfig({ ...base, VISION_EXTRA_BODY: '{"reasoning_effort":"low"}' });
    expect(config.visionExtraBody).toEqual({ reasoning_effort: 'low' });
  });

  it('serves the test page only when asked', () => {
    expect(loadConfig(base).testPage).toBe(false);
    expect(loadConfig({ ...base, TEST_PAGE: 'true' }).testPage).toBe(true);
  });

  it('keeps text-to-speech off unless asked for', () => {
    const off = loadConfig(base);
    expect(off).toMatchObject({ ttsEnabled: false, ttsVoice: 'af_heart', audioDir: './data/audio' });
    expect(off.modelCacheDir).toBeUndefined();
    const on = loadConfig({ ...base, TTS_ENABLED: 'true', TTS_VOICE: 'am_michael', MODEL_CACHE_DIR: '/data/models' });
    expect(on).toMatchObject({ ttsEnabled: true, ttsVoice: 'am_michael', modelCacheDir: '/data/models' });
  });

  it('reads an optional fallback model', () => {
    expect(loadConfig(base).visionFallbackModels).toEqual([]);
    expect(loadConfig({ ...base, VISION_FALLBACK_MODEL: 'kr/claude-haiku-4.5' }).visionFallbackModels).toEqual([
      'kr/claude-haiku-4.5',
    ]);
    expect(
      loadConfig({ ...base, VISION_FALLBACK_MODEL: ' a/one , b/two ,, ' }).visionFallbackModels,
    ).toEqual(['a/one', 'b/two']);
  });

  it.each(['not json', '[1,2]', '"low"', '5'])('rejects %s', (value) => {
    expect(() => loadConfig({ ...base, VISION_EXTRA_BODY: value })).toThrow(/VISION_EXTRA_BODY/);
  });
});
