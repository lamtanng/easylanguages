import sharp from 'sharp';

export type ImageKind = 'jpeg' | 'png';

/** A photo ready to send to a model: upright, metadata-free, at most MAX_EDGE px. */
export interface CleanImage {
  kind: 'jpeg';
  mime: 'image/jpeg';
  data: Buffer;
  width: number;
  height: number;
}

/** The longest side sent to a model. The app already sends 1600, so this rarely shrinks anything. */
export const MAX_EDGE = 1600;

/** Refuse absurd dimensions before decoding (a 20000 x 20000 PNG is tiny on disk but huge in memory). */
const MAX_INPUT_PIXELS = 50_000_000;

const PNG_SIGNATURE = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);

// No cache: photos are processed once and never reused.
sharp.cache(false);

export function detectImage(data: Buffer): ImageKind | null {
  if (data.length > 3 && data[0] === 0xff && data[1] === 0xd8 && data[2] === 0xff) {
    return 'jpeg';
  }
  if (data.length > 8 && data.subarray(0, 8).equals(PNG_SIGNATURE)) return 'png';
  return null;
}

/**
 * Prepares an uploaded photo for a model. Returns null for anything that is
 * not a readable JPEG or PNG.
 *
 *  - **Turns the picture upright using its EXIF orientation.** Phones store a
 *    portrait shot as sideways pixels plus a rotate flag. The app shows the
 *    rotated picture, so a model must see the same rotated picture: otherwise
 *    the points it gives land on the wrong spots (a 90 degree turn).
 *  - Removes all metadata (EXIF with GPS, XMP, comments, text chunks) before
 *    the photo goes to any provider. Nothing is carried over, orientation
 *    included, because the pixels are already upright.
 *  - Shrinks to MAX_EDGE (never enlarges) and always answers a JPEG.
 */
export async function prepareImage(data: Buffer): Promise<CleanImage | null> {
  if (detectImage(data) === null) return null;
  try {
    const { data: out, info } = await sharp(data, {
      failOn: 'error',
      limitInputPixels: MAX_INPUT_PIXELS,
    })
      .rotate()
      .resize({ width: MAX_EDGE, height: MAX_EDGE, fit: 'inside', withoutEnlargement: true })
      .flatten({ background: '#ffffff' })
      .jpeg({ quality: 88 })
      .toBuffer({ resolveWithObject: true });
    return { kind: 'jpeg', mime: 'image/jpeg', data: out, width: info.width, height: info.height };
  } catch {
    return null;
  }
}
