import { image } from '@kit.ImageKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { PathUtils } from './PathUtils'
import { CandyPalette, candyPalette, DEFAULT_CANDY } from './CandyPalette'

export const COVER_EDGE = 64

export interface LyricCover {
  palette: CandyPalette
  pixels?: Uint8Array
  aspect?: number
  blurred?: ArrayBuffer
}

const fallback: LyricCover = { palette: DEFAULT_CANDY }
const covers = new Map<string, LyricCover>()

// A transposed box pass lets both axes use the same sliding window with clamped edges.
function soften(src: Uint8Array, out: Uint8Array): void {
  const n = COVER_EDGE
  const radius = 3
  for (let y = 0; y < n; y++) {
    for (let channel = 0; channel < 3; channel++) {
      const base = y * n * 4 + channel
      let sum = src[base] * (radius + 1)
      for (let j = 1; j <= radius; j++) {
        sum += src[base + j * 4]
      }
      for (let x = 0; x < n; x++) {
        out[(x * n + y) * 4 + channel] = Math.round(sum / (radius * 2 + 1))
        sum += src[base + Math.min(n - 1, x + radius + 1) * 4] - src[base + Math.max(0, x - radius) * 4]
      }
    }
  }
}

// Only chat requests this texture. Keep it across surface recreation, never per frame.
export function chatBackdrop(cover: LyricCover): ArrayBuffer | undefined {
  if (cover.blurred || !cover.pixels) {
    return cover.blurred
  }
  const pixels = cover.pixels
  const temp = new Uint8Array(pixels.length)
  for (let i = 0; i < pixels.length; i += 4) {
    const alpha = pixels[i + 3] / 255
    for (let c = 0; c < 3; c++) {
      pixels[i + c] = Math.round(pixels[i + c] * alpha + 242 * (1 - alpha))
    }
    pixels[i + 3] = 255
  }
  for (let pass = 0; pass < 3; pass++) {
    soften(pixels, temp)
    soften(temp, pixels)
  }
  cover.blurred = pixels.buffer as ArrayBuffer
  cover.pixels = undefined
  return cover.blurred
}

export async function loadLyricCover(mediaKey: string): Promise<LyricCover> {
  if (!mediaKey || !PathUtils.appContext || mediaKey.includes('/') || mediaKey.includes('\\')) {
    return fallback
  }
  const path = PathUtils.coverPath + mediaKey
  let source: image.ImageSource | undefined
  let bitmap: image.PixelMap | undefined
  try {
    const stat = await fs.stat(path)
    if (!stat.isFile() || !stat.size) {
      return fallback
    }
    const key = `${mediaKey}:${stat.size}:${stat.mtime}:${stat.ctime}`
    const cached = covers.get(key)
    if (cached) {
      return cached
    }
    source = image.createImageSource(path)
    const size = (await source.getImageInfo()).size
    bitmap = await source.createPixelMap({
      desiredSize: { width: COVER_EDGE, height: COVER_EDGE },
      desiredPixelFormat: image.PixelMapFormat.RGBA_8888
    })
    const buffer = new ArrayBuffer(COVER_EDGE * COVER_EDGE * 4)
    await bitmap.readPixelsToBuffer(buffer)
    const pixels = new Uint8Array(buffer)
    const palette = candyPalette(pixels)
    if (palette === DEFAULT_CANDY) {
      return fallback
    }
    const cover: LyricCover = { palette, pixels, aspect: size.width / size.height }
    if (covers.size >= 64) {
      for (const oldest of covers.keys()) {
        covers.delete(oldest)
        break
      }
    }
    covers.set(key, cover)
    return cover
  } catch (_) {
    return fallback
  } finally {
    await bitmap?.release().catch(() => {
    })
    await source?.release().catch(() => {
    })
  }
}
