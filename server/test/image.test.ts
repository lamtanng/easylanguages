import sharp from 'sharp';
import { describe, expect, it } from 'vitest';

import { MAX_EDGE, detectImage, prepareImage } from '../src/image.js';
import { exifSegment, jpeg } from './helpers.js';

const comment = Buffer.from([0xff, 0xfe, 0x00, 0x08, 0x73, 0x65, 0x63, 0x72, 0x65, 0x74]);

/** A w x h picture whose top-left quarter is red and the rest blue. */
async function quarterRed(
  w: number,
  h: number,
  orientation?: number,
  format: 'jpeg' | 'png' = 'jpeg',
): Promise<Buffer> {
  const red = await sharp({
    create: { width: w / 2, height: h / 2, channels: 3, background: { r: 255, g: 0, b: 0 } },
  })
    .png()
    .toBuffer();
  let image = sharp({
    create: { width: w, height: h, channels: 3, background: { r: 0, g: 0, b: 255 } },
  }).composite([{ input: red, left: 0, top: 0 }]);
  if (orientation) image = image.withMetadata({ orientation });
  return format === 'png' ? image.png().toBuffer() : image.jpeg({ quality: 95 }).toBuffer();
}

/** Colour at the middle of a corner quarter of a decoded picture. */
async function corner(data: Buffer, where: 'tl' | 'tr' | 'bl' | 'br'): Promise<'red' | 'blue' | 'other'> {
  const { data: raw, info } = await sharp(data).raw().toBuffer({ resolveWithObject: true });
  const x = where.endsWith('l') ? Math.floor(info.width / 4) : Math.floor((info.width * 3) / 4);
  const y = where.startsWith('t') ? Math.floor(info.height / 4) : Math.floor((info.height * 3) / 4);
  const at = (y * info.width + x) * info.channels;
  const [r, g, b] = [raw[at]!, raw[at + 1]!, raw[at + 2]!];
  if (r > 180 && g < 80 && b < 80) return 'red';
  if (b > 180 && r < 80 && g < 80) return 'blue';
  return 'other';
}

describe('prepareImage', () => {
  it('removes EXIF/GPS and comments but keeps the picture', async () => {
    const original = jpeg([exifSegment(), comment]);
    expect(original.includes(Buffer.from('GPS-LATITUDE'))).toBe(true);
    const cleaned = (await prepareImage(original))!;
    expect(cleaned.mime).toBe('image/jpeg');
    expect(cleaned.data.includes(Buffer.from('GPS-LATITUDE'))).toBe(false);
    expect(cleaned.data.includes(Buffer.from('secret'))).toBe(false);
    expect(cleaned.data.includes(Buffer.from('Exif'))).toBe(false);
    expect(detectImage(cleaned.data)).toBe('jpeg');
    expect((await sharp(cleaned.data).metadata()).exif).toBeUndefined();
    expect([cleaned.width, cleaned.height]).toEqual([16, 12]);
  });

  it('removes real EXIF GPS data written by a camera', async () => {
    const withGps = await sharp(jpeg())
      .withExif({ IFD0: { Make: 'PhoneMaker' }, IFD3: { GPSLatitudeRef: 'N', GPSLatitude: '10/1 46/1 0/1' } })
      .jpeg()
      .toBuffer();
    expect((await sharp(withGps).metadata()).exif).toBeDefined();
    const cleaned = (await prepareImage(withGps))!;
    expect((await sharp(cleaned.data).metadata()).exif).toBeUndefined();
    expect(cleaned.data.includes(Buffer.from('PhoneMaker'))).toBe(false);
  });

  describe('turns the picture upright using its EXIF orientation', () => {
    // The flag says how to rotate the stored pixels to show the picture
    // upright. 6 = 90 degrees clockwise, 8 = 90 counter-clockwise, 3 = 180.
    it('orientation 6 (an iPhone portrait shot): 90 degrees clockwise', async () => {
      const stored = await quarterRed(120, 80, 6); // stored sideways: 120 wide, 80 high
      expect((await sharp(stored).metadata()).orientation).toBe(6);
      const upright = (await prepareImage(stored))!;
      // Upright it is 80 wide and 120 high, and the red corner moved top-left -> top-right.
      expect([upright.width, upright.height]).toEqual([80, 120]);
      expect(await corner(upright.data, 'tr')).toBe('red');
      expect(await corner(upright.data, 'tl')).toBe('blue');
      expect((await sharp(upright.data).metadata()).orientation).toBeUndefined();
    });

    it('orientation 8: 90 degrees counter-clockwise', async () => {
      const upright = (await prepareImage(await quarterRed(120, 80, 8)))!;
      expect([upright.width, upright.height]).toEqual([80, 120]);
      expect(await corner(upright.data, 'bl')).toBe('red');
      expect(await corner(upright.data, 'tl')).toBe('blue');
    });

    it('orientation 3: upside down', async () => {
      const upright = (await prepareImage(await quarterRed(120, 80, 3)))!;
      expect([upright.width, upright.height]).toEqual([120, 80]);
      expect(await corner(upright.data, 'br')).toBe('red');
    });

    it('no orientation, or 1: the picture is left as it is', async () => {
      for (const orientation of [undefined, 1]) {
        const upright = (await prepareImage(await quarterRed(120, 80, orientation)))!;
        expect([upright.width, upright.height]).toEqual([120, 80]);
        expect(await corner(upright.data, 'tl')).toBe('red');
      }
    });

    it('a rotated photo that is also larger than the limit ends upright and within it', async () => {
      const stored = await quarterRed(3200, 2400, 6);
      const upright = (await prepareImage(stored))!;
      expect([upright.width, upright.height]).toEqual([1200, 1600]);
      expect(await corner(upright.data, 'tr')).toBe('red');
    });
  });

  it('shrinks big photos to the limit and never enlarges small ones', async () => {
    const big = (await prepareImage(await quarterRed(3200, 2400)))!;
    expect([big.width, big.height]).toEqual([MAX_EDGE, 1200]);
    const small = (await prepareImage(await quarterRed(120, 80)))!;
    expect([small.width, small.height]).toEqual([120, 80]);
  });

  it('turns a PNG into a JPEG, with transparency shown on white', async () => {
    const transparent = await sharp({
      create: { width: 40, height: 40, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } },
    })
      .png()
      .toBuffer();
    expect(detectImage(transparent)).toBe('png');
    const out = (await prepareImage(transparent))!;
    expect(out.mime).toBe('image/jpeg');
    const { data: raw, channels } = await sharp(out.data).raw().toBuffer({ resolveWithObject: true }).then((r) => ({ data: r.data, channels: r.info.channels }));
    expect([raw[0], raw[1], raw[2]].every((v) => v! > 245)).toBe(true);
    expect(channels).toBe(3);
  });

  it('rejects other formats and damaged files', async () => {
    expect(await prepareImage(Buffer.from('GIF89a....'))).toBeNull();
    expect(await prepareImage(Buffer.from('<html></html>'))).toBeNull();
    expect(await prepareImage(Buffer.from([0xff, 0xd8, 0xff, 0xe1, 0xff, 0xff, 1]))).toBeNull();
    // A PNG signature with nothing sensible after it.
    expect(
      await prepareImage(Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.from('nope')])),
    ).toBeNull();
    expect(await prepareImage(Buffer.alloc(0))).toBeNull();
  });
});
