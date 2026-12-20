export interface CandyPalette {
  paper: number[]
  accents: string[]
}

export const DEFAULT_CANDY: CandyPalette = {
  paper: [0x87DFC9, 0xFFADBA, 0xBEA9ED, 0xFFCE58],
  accents: ['#FF537A', '#21B59F', '#FFB425', '#A27AE9']
}

function rgb(h: number, saturation: number, lightness: number): number {
  const a = saturation * Math.min(lightness, 1 - lightness)
  const channel = (offset: number): number => {
    const k = (offset + h / 30) % 12
    return Math.round(255 * (lightness - a * Math.max(-1, Math.min(k - 3, 9 - k, 1))))
  }
  return (channel(0) << 16) | (channel(8) << 8) | channel(4)
}

function separated(hues: number[], hue: number): boolean {
  for (const other of hues) {
    const delta = Math.abs(other - hue)
    if (Math.min(delta, 360 - delta) < 28) {
      return false
    }
  }
  return true
}

// A circular hue histogram keeps similar shades together and ignores transparent borders.
export function candyPalette(pixels: Uint8Array): CandyPalette {
  const weights = new Array<number>(36).fill(0)
  let visible = 0
  let chroma = 0
  for (let i = 0; i + 3 < pixels.length; i += 4) {
    if (pixels[i + 3] < 128) {
      continue
    }
    visible++
    const r = pixels[i]
    const g = pixels[i + 1]
    const b = pixels[i + 2]
    const max = Math.max(r, g, b)
    const range = max - Math.min(r, g, b)
    if (range < 18) {
      continue
    }
    const sector = max === r ? (g - b) / range : max === g ? 2 + (b - r) / range : 4 + (r - g) / range
    const bin = Math.round((sector + 6) * 6) % 36
    weights[bin] += range
    chroma += range
  }
  if (!visible) {
    return DEFAULT_CANDY
  }
  const muted = chroma < visible * 3
  const hues: number[] = muted ? [212, 260, 330, 188] : []
  while (hues.length < 4) {
    let best = -1
    let peak = chroma * 0.05
    for (let i = 0; i < weights.length; i++) {
      const score = weights[i] + (weights[(i + 35) % 36] + weights[(i + 1) % 36]) * 0.5
      if (score > peak && separated(hues, i * 10)) {
        peak = score
        best = i
      }
    }
    if (best < 0) {
      break
    }
    hues.push(best * 10)
  }
  // Monochromatic covers get neighbouring hues before a contrasting accent.
  for (const offset of [34, -34, 155, 90, 210, 270]) {
    if (hues.length === 4) {
      break
    }
    const hue = (hues[0] + offset + 360) % 360
    if (separated(hues, hue)) {
      hues.push(hue)
    }
  }
  const paper: number[] = []
  const accents: string[] = []
  for (const hue of hues) {
    paper.push(rgb(hue, muted ? 0.33 : 0.72, muted ? 0.81 : 0.76))
    const ink = rgb(hue, muted ? 0.45 : 0.79, hue > 45 && hue < 185 ? 0.41 : 0.56)
    accents.push('#' + ink.toString(16).padStart(6, '0'))
  }
  return { paper, accents }
}
