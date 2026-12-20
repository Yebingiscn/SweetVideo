import { LengthMetricsUnit } from '@kit.ArkUI'
import { CandyPalette } from './CandyPalette'
import { DanmakuGL } from './DanmakuGL'

// Stored menu indices. Slots 1–6 are scenery, 10–57 lyrics, 58 translation.
export enum Scenery {
  Stars = 3,
  Ink = 4,
  Glow = 5
}

export function lyricCanvas(w: number, h: number): OffscreenCanvasRenderingContext2D {
  return new OffscreenCanvasRenderingContext2D(w, h, new RenderingContextSettings(true), LengthMetricsUnit.PX)
}

export function lyricTexture(gl: DanmakuGL, id: number, c: OffscreenCanvasRenderingContext2D,
  w: number, h: number): void {
  if (!gl.uploadSprite(id, w, h, c.getImageData(0, 0, w, h).data.buffer as ArrayBuffer)) {
    throw new Error('Lyric texture upload failed')
  }
}

const W = 896
const H = 576

// The same sky and mountain contours survive a seek or a surface recreation.
class Pattern {
  private seed: number = 8731

  next(): number {
    this.seed = this.seed * 16807 % 2147483647
    return this.seed / 2147483647
  }
}

function pool(c: OffscreenCanvasRenderingContext2D, x: number, y: number, radius: number, color: string): void {
  const light = c.createRadialGradient(x, y, 0, x, y, radius)
  light.addColorStop(0, color)
  light.addColorStop(1, 'rgba(0,0,0,0)')
  c.fillStyle = light
  c.fillRect(x - radius, y - radius, 2 * radius, 2 * radius)
}

function disc(c: OffscreenCanvasRenderingContext2D, x: number, y: number, radius: number, color: string): void {
  c.fillStyle = color
  c.beginPath()
  c.arc(x, y, radius, 0, 2 * Math.PI)
  c.fill()
}

function stars(gl: DanmakuGL, c: OffscreenCanvasRenderingContext2D, random: Pattern): void {
  const sky = c.createLinearGradient(0, 0, 0, H)
  sky.addColorStop(0, '#070D2C')
  sky.addColorStop(0.57, '#242959')
  sky.addColorStop(0.82, '#7169A4')
  sky.addColorStop(1, '#F4A9AB')
  c.fillStyle = sky
  c.fillRect(0, 0, W, H)
  pool(c, 80, 290, 410, 'rgba(29,141,196,0.43)')
  pool(c, 690, 55, 320, 'rgba(119,83,215,0.52)')
  for (let i = 0; i < 1200; i++) {
    const x = random.next() * W
    const y = i < 680 ? random.next() * H * 0.88 :
      365 - x * 0.46 + (random.next() + random.next() - 1) * 142
    const r = random.next()
    c.globalAlpha = 0.16 + random.next() * 0.75
    c.fillStyle = i % 6 === 0 ? '#FFDBAC' : '#D6EDFF'
    c.fillRect(x, y, 0.65 + 1.6 * r * r, 0.65 + 1.6 * r * r)
  }
  c.globalAlpha = 1
  for (let layer = 0; layer < 3; layer++) {
    c.fillStyle = ['#474775', '#27294F', '#101634'][layer]
    c.beginPath()
    c.moveTo(0, H)
    for (let x = 0; x <= W; x += 2) {
      const y = 472 + 38 * layer - 56 * Math.pow(Math.abs(2 * x / W - 1), 2) +
        17 * Math.sin(x / 78 + layer * 3) + 7 * Math.sin(x / 24) - random.next() * 6
      c.lineTo(x, y)
    }
    c.lineTo(W, H)
    c.fill()
  }
  const moon = lyricCanvas(192, 192)
  pool(moon, 96, 96, 95, 'rgba(255,221,153,0.48)')
  moon.fillStyle = '#FFF1C7'
  moon.beginPath()
  moon.arc(96, 96, 44, -0.23, 4.27)
  moon.bezierCurveTo(48, 111, 114, 143, 139, 86)
  moon.fill()
  lyricTexture(gl, 2, moon, 192, 192)
  const star = lyricCanvas(80, 80)
  pool(star, 40, 40, 40, 'rgba(182,220,255,0.85)')
  star.fillStyle = '#FFF8DE'
  star.beginPath()
  star.moveTo(40, 2)
  for (let k = 1; k < 8; k++) {
    const r = k % 2 ? 6 : 36
    star.lineTo(40 + r * Math.sin(k * Math.PI / 4), 40 - r * Math.cos(k * Math.PI / 4))
  }
  star.closePath()
  star.fill()
  lyricTexture(gl, 3, star, 80, 80)
  const comet = lyricCanvas(256, 96)
  const tail = comet.createLinearGradient(10, 85, 246, 8)
  tail.addColorStop(0, '#FFFFFF')
  tail.addColorStop(1, 'rgba(131,180,255,0)')
  comet.fillStyle = tail
  comet.beginPath()
  comet.moveTo(10, 83)
  comet.lineTo(250, 5)
  comet.lineTo(10, 87)
  comet.fill()
  pool(comet, 10, 85, 12, '#FAFCFF')
  lyricTexture(gl, 4, comet, 256, 96)
}

function ink(gl: DanmakuGL, c: OffscreenCanvasRenderingContext2D, random: Pattern): void {
  c.fillStyle = '#F6F0DF'
  c.fillRect(0, 0, W, H)
  // Layered washes fade towards the valley. Small broken strokes suggest rock texture.
  for (let layer = 0; layer < 5; layer++) {
    const wash = c.createLinearGradient(0, 265 + layer * 38, 0, 480 + layer * 36)
    wash.addColorStop(0, ['#BEC9BF', '#98AFA6', '#688881', '#385F5C', '#173F40'][layer])
    wash.addColorStop(1, 'rgba(227,231,211,0.08)')
    c.fillStyle = wash
    let rough = 0
    for (let x = 0; x < W; x++) {
      const edge = Math.abs(2 * x / W - 1)
      rough = rough * 0.94 + (random.next() - 0.5) * 6
      const y = 420 + layer * 37 - edge * (135 + 58 * Math.sin(x / 60 + layer * 2) +
        27 * Math.cos(x / 21 + layer) + 12 * Math.sin(x / 9)) + rough
      c.fillRect(x, y, 1.15, H - y)
      if (random.next() > 0.65) {
        c.globalAlpha = 0.22
        c.fillRect(x, y - random.next() * 10, 1, random.next() * 67)
        c.globalAlpha = 1
      }
    }
  }
  for (let i = 0; i < 1900; i++) {
    c.fillStyle = i % 2 ? 'rgba(98,68,36,0.07)' : 'rgba(255,255,255,0.34)'
    c.fillRect(random.next() * W, random.next() * H, 1 + random.next() * 2, 1)
  }
  // Flock above the ridge.
  c.strokeStyle = '#43534D'
  for (let i = 0; i < 5; i++) {
    const x = 105 + i * 29
    const y = 173 - 8 * i + Math.sin(i * 1.6) * 19
    const r = 7 + random.next() * 9
    c.lineWidth = r * 0.13
    c.beginPath()
    c.moveTo(x - r, y - r * 0.35)
    c.quadraticCurveTo(x - 3, y - 3, x, y + 3)
    c.quadraticCurveTo(x + 3, y - 5, x + r, y - 7)
    c.stroke()
  }
  const sun = lyricCanvas(160, 160)
  disc(sun, 80, 80, 75, '#D9573F')
  sun.fillStyle = 'rgba(246,240,223,0.45)'
  for (let i = 0; i < 16; i++) {
    sun.fillRect(random.next() * 85, 103 + random.next() * 45, random.next() * 82, 1.5)
  }
  lyricTexture(gl, 2, sun, 160, 160)
  const petal = lyricCanvas(60, 48)
  petal.fillStyle = 'rgba(172,53,39,0.68)'
  petal.beginPath()
  petal.moveTo(4, 42)
  petal.quadraticCurveTo(11, 7, 54, 6)
  petal.quadraticCurveTo(47, 40, 4, 42)
  petal.fill()
  lyricTexture(gl, 3, petal, 60, 48)
}

export function titleSeal(gl: DanmakuGL, title: string): number[] {
  const chars = Array.from(title.replace(/\s+/g, ' '))
  const count = Math.min(chars.length, 24)
  if (chars.length > count) {
    chars[count - 1] = '⋮'
  }
  const columns = Math.ceil(count / 8)
  const rows = Math.ceil(count / columns)
  const width = 18 + columns * 46
  const height = 20 + rows * 46
  const seal = lyricCanvas(width, height)
  seal.fillStyle = '#AE392A'
  seal.fillRect(2, 2, width - 4, height - 4)
  seal.strokeStyle = '#F8E9CB'
  seal.lineWidth = 2
  seal.strokeRect(6, 6, width - 12, height - 12)
  seal.textAlign = 'center'
  seal.textBaseline = 'middle'
  seal.font = '36px serif'
  seal.fillStyle = '#FFF1D7'
  for (let i = 0; i < count; i++) {
    seal.fillText(chars[i], width - 32 - Math.floor(i / rows) * 46, 32 + (i % rows) * 46)
  }
  lyricTexture(gl, 4, seal, width, height)
  return [width, height]
}

function glow(gl: DanmakuGL, c: OffscreenCanvasRenderingContext2D, palette: CandyPalette): void {
  const base = c.createLinearGradient(0, H, W, 0)
  base.addColorStop(0, '#121932')
  base.addColorStop(0.55, '#261B47')
  base.addColorStop(1, '#101731')
  c.fillStyle = base
  c.fillRect(0, 0, W, H)
  for (let i = 0; i < 3; i++) {
    const light = lyricCanvas(256, 256)
    light.globalAlpha = 0.85
    pool(light, 128, 128, 128, palette.accents[i])
    lyricTexture(gl, i + 2, light, 256, 256)
  }
  const silk = lyricCanvas(768, 320)
  const gradient = silk.createLinearGradient(0, 0, 768, 0)
  gradient.addColorStop(0, palette.accents[0])
  gradient.addColorStop(0.48, '#FFF9E9')
  gradient.addColorStop(1, palette.accents[1])
  silk.strokeStyle = gradient
  for (let j = 0; j < 60; j++) {
    silk.globalAlpha = 0.035 + 0.2 * Math.pow(1 - j / 60, 4)
    silk.lineWidth = j % 6 ? 1.3 : 2.2
    silk.beginPath()
    silk.moveTo(0, 190 - j * 2)
    silk.bezierCurveTo(255, -118 + j * 5, 510, 431 - j * 4, 768, 123 + j * 2)
    silk.stroke()
  }
  lyricTexture(gl, 5, silk, 768, 320)
}

export function scenicAssets(gl: DanmakuGL, theme: Scenery, palette: CandyPalette): void {
  const c = lyricCanvas(W, H)
  const random = new Pattern()
  if (theme === Scenery.Stars) {
    stars(gl, c, random)
  } else if (theme === Scenery.Ink) {
    ink(gl, c, random)
  } else {
    glow(gl, c,
      palette)
  }
  lyricTexture(gl, 1, c, W, H)
}
