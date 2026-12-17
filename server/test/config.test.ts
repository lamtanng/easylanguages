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

  it('reads an optional fallback model', () => {
    expect(loadConfig(base).visionFallbackModel).toBeUndefined();
    expect(loadConfig({ ...base, VISION_FALLBACK_MODEL: 'kr/claude-haiku-4.5' }).visionFallbackModel).toBe(
      'kr/claude-haiku-4.5',
    );
  });

  it.each(['not json', '[1,2]', '"low"', '5'])('rejects %s', (value) => {
    expect(() => loadConfig({ ...base, VISION_EXTRA_BODY: value })).toThrow(/VISION_EXTRA_BODY/);
  });
});
