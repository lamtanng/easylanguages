import { describe, expect, it } from 'vitest';

import { detectImage, stripMetadata } from '../src/image.js';
import { exifSegment, jpeg } from './helpers.js';

const comment = Buffer.from([0xff, 0xfe, 0x00, 0x08, 0x73, 0x65, 0x63, 0x72, 0x65, 0x74]);

function png(chunks: [string, Buffer][]): Buffer {
  const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  const parts = chunks.map(([type, data]) => {
    const length = Buffer.alloc(4);
    length.writeUInt32BE(data.length);
    return Buffer.concat([length, Buffer.from(type, 'latin1'), data, Buffer.alloc(4)]);
  });
  return Buffer.concat([signature, ...parts]);
}

describe('stripMetadata', () => {
  it('removes EXIF/GPS and comments from a JPEG but keeps the picture data', () => {
    const original = jpeg([exifSegment(), comment]);
    expect(original.includes(Buffer.from('GPS-LATITUDE'))).toBe(true);
    const cleaned = stripMetadata(original)!;
    expect(cleaned.mime).toBe('image/jpeg');
    expect(cleaned.data.includes(Buffer.from('GPS-LATITUDE'))).toBe(false);
    expect(cleaned.data.includes(Buffer.from('secret'))).toBe(false);
    // JFIF header, quantisation table and scan data survive.
    expect(cleaned.data.includes(Buffer.from('JFIF'))).toBe(true);
    expect(cleaned.data.subarray(-2)).toEqual(Buffer.from([0xff, 0xd9]));
    expect(detectImage(cleaned.data)).toBe('jpeg');
    expect(stripMetadata(cleaned.data)!.data).toEqual(cleaned.data);
  });

  it('drops text and EXIF chunks from a PNG', () => {
    const original = png([
      ['IHDR', Buffer.alloc(13)],
      ['tEXt', Buffer.from('Comment\0home address')],
      ['eXIf', Buffer.from('GPS')],
      ['IDAT', Buffer.from([1, 2, 3])],
      ['IEND', Buffer.alloc(0)],
    ]);
    const cleaned = stripMetadata(original)!;
    expect(cleaned.mime).toBe('image/png');
    expect(cleaned.data.includes(Buffer.from('home address'))).toBe(false);
    expect(cleaned.data.includes(Buffer.from('eXIf'))).toBe(false);
    expect(cleaned.data.includes(Buffer.from('IDAT'))).toBe(true);
  });

  it('rejects other formats and damaged files', () => {
    expect(stripMetadata(Buffer.from('GIF89a....'))).toBeNull();
    expect(stripMetadata(Buffer.from('<html></html>'))).toBeNull();
    expect(stripMetadata(Buffer.from([0xff, 0xd8, 0xff, 0xe1, 0xff, 0xff, 1]))).toBeNull();
    expect(
      stripMetadata(png([['IHDR', Buffer.alloc(13)], ['IDAT', Buffer.from([1])]])),
    ).toBeNull();
  });
});
