export type ImageKind = 'jpeg' | 'png';

export interface CleanImage {
  kind: ImageKind;
  mime: string;
  data: Buffer;
}

const PNG_SIGNATURE = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);

export function detectImage(data: Buffer): ImageKind | null {
  if (data.length > 3 && data[0] === 0xff && data[1] === 0xd8 && data[2] === 0xff) {
    return 'jpeg';
  }
  if (data.length > 8 && data.subarray(0, 8).equals(PNG_SIGNATURE)) return 'png';
  return null;
}

/**
 * Removes metadata (EXIF with GPS, XMP, comments, text chunks) before the
 * photo is sent to any model provider. Returns null for a damaged file.
 */
export function stripMetadata(data: Buffer): CleanImage | null {
  const kind = detectImage(data);
  if (kind === 'jpeg') {
    const out = stripJpeg(data);
    return out && { kind, mime: 'image/jpeg', data: out };
  }
  if (kind === 'png') {
    const out = stripPng(data);
    return out && { kind, mime: 'image/png', data: out };
  }
  return null;
}

function stripJpeg(data: Buffer): Buffer | null {
  const parts: Buffer[] = [data.subarray(0, 2)];
  let pos = 2;
  while (pos < data.length) {
    if (data[pos] !== 0xff) return null;
    // Fill bytes before a marker are legal.
    while (data[pos] === 0xff) pos++;
    const marker = data[pos];
    if (marker === undefined) return null;
    pos++;
    if (marker === 0xd9) {
      parts.push(Buffer.from([0xff, 0xd9]));
      return Buffer.concat(parts);
    }
    if (marker === 0xda) {
      // Start of scan: the rest is entropy-coded data up to the end.
      parts.push(Buffer.from([0xff, marker]), data.subarray(pos));
      return Buffer.concat(parts);
    }
    if (marker === 0x01 || (marker >= 0xd0 && marker <= 0xd7)) {
      parts.push(Buffer.from([0xff, marker]));
      continue;
    }
    if (pos + 2 > data.length) return null;
    const length = data.readUInt16BE(pos);
    if (length < 2 || pos + length > data.length) return null;
    const dropped =
      (marker >= 0xe1 && marker <= 0xef) || // APPn except JFIF (APP0)
      marker === 0xfe; // comment
    if (!dropped) {
      parts.push(Buffer.from([0xff, marker]), data.subarray(pos, pos + length));
    }
    pos += length;
  }
  return null;
}

const KEEP_PNG_CHUNKS = new Set([
  'IHDR', 'PLTE', 'IDAT', 'IEND', 'tRNS', 'gAMA', 'cHRM', 'sRGB', 'iCCP', 'sBIT', 'pHYs',
]);

function stripPng(data: Buffer): Buffer | null {
  const parts: Buffer[] = [PNG_SIGNATURE];
  let pos = 8;
  let sawEnd = false;
  while (pos + 12 <= data.length) {
    const length = data.readUInt32BE(pos);
    const type = data.toString('latin1', pos + 4, pos + 8);
    const end = pos + 12 + length;
    if (end > data.length) return null;
    if (KEEP_PNG_CHUNKS.has(type)) parts.push(data.subarray(pos, end));
    pos = end;
    if (type === 'IEND') {
      sawEnd = true;
      break;
    }
  }
  return sawEnd ? Buffer.concat(parts) : null;
}
