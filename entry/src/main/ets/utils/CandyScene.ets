import { LengthMetricsUnit } from '@kit.ArkUI'
import { CandyPalette, DEFAULT_CANDY } from './CandyPalette'
import { candyIndex, CandyLine } from './CandyLyrics'
import { DanmakuGL, SCENE_BASE } from './DanmakuGL'

const INK = '#722740'
// Slots 59..98 cache four transitions, leaving the glyph and caption IDs intact.
const STEPS = 10
const BACKDROP = 59
const PAGE = 48
const SIDE = 144

function surface(w: number, h: number): OffscreenCanvasRenderingContext2D {
  return new OffscreenCanvasRenderingContext2D(w, h, new RenderingContextSettings(true), LengthMetricsUnit.PX)
}

function upload(gl: DanmakuGL, id: number, c: OffscreenCanvasRenderingContext2D, w: number, h: number): void {
  if (!gl.uploadSprite(id, w, h, c.getImageData(0, 0, w, h).data.buffer as ArrayBuffer)) {
    throw new Error('Candy sprite upload failed')
  }
}

function paper(gl: DanmakuGL, w: number, h: number): void {
  const c = surface(w, h)
  c.fillStyle = 'rgba(255,255,255,0.26)'
  for (let x = 0; x < w; x += 36) {
    c.fillRect(x, 0, 18, h)
  }
  for (let y = 0; y < h; y += 36) {
    c.fillRect(0, y, w, 18)
  }
  c.translate(w / 2, h / 2)
  c.beginPath()
  for (let i = 0; i <= 640; i++) {
    const a = i * Math.PI / 320
    const wave = 1 + 0.018 * Math.cos(32 * a)
    const x = w * 0.455 * Math.cos(a) * wave
    const y = h * (0.402 * Math.sin(a) * wave - 0.04 * Math.cos(a))
    if (i === 0) {
      c.moveTo(x, y)
    } else {
      c.lineTo(x, y)
    }
  }
  c.closePath()
  c.strokeStyle = INK
  c.lineWidth = 6
  c.stroke()
  c.strokeStyle = '#FF8597'
  c.lineWidth = 4
  c.stroke()
  c.fillStyle = '#FFF8DF'
  c.fill()
  for (let i = 0; i < 96; i++) {
    const a = i * Math.PI / 48
    c.fillStyle = '#F8B38F'
    c.beginPath()
    c.arc(w * 0.43 * Math.cos(a), h * (0.36 * Math.sin(a) - 0.04 * Math.cos(a)), 1.6, 0, 2 * Math.PI)
    c.fill()
  }
  upload(gl, 1, c, w, h)
}

function decorations(gl: DanmakuGL, accents: string[]): void {
  for (let i = 0; i < 4; i++) {
    const c = surface(208, 208)
    c.translate(104, 104)
    c.rotate(i % 2 ? 0.4 : -0.5)
    c.lineWidth = 5
    c.lineJoin = 'round'
    c.strokeStyle = INK
    c.fillStyle = accents[i]
    for (let k = 0; k < 2; k++) {
      c.beginPath()
      c.moveTo(20, 0)
      c.lineTo(91, -38)
      c.lineTo(83, 0)
      c.lineTo(91, 38)
      c.closePath()
      c.fill()
      c.stroke()
      c.rotate(Math.PI)
    }
    c.beginPath()
    c.arc(0, 0, 54, 0, Math.PI * 2)
    c.fill()
    c.stroke()
    c.lineWidth = 15
    c.strokeStyle = '#FFF8DF'
    for (let k = 0; k < 5; k++) {
      c.beginPath()
      c.arc(0, 0, 40, 0, 0.58)
      c.stroke()
      c.rotate(Math.PI * 0.4)
    }
    upload(gl, 2 + i, c, 208, 208)
    const star = surface(48, 48)
    star.fillStyle = accents[i]
    star.beginPath()
    star.moveTo(24, 0)
    for (let k = 1; k < 8; k++) {
      const r = k % 2 ? 7 : 24
      star.lineTo(24 + r * Math.sin(k * Math.PI / 4), 24 - r * Math.cos(k * Math.PI / 4))
    }
    star.closePath()
    star.fill()
    upload(gl, 6 + i, star, 48, 48)
  }
}

function letter(gl: DanmakuGL, id: number, ch: string, color: string, tilt: number): void {
  const c = surface(SIDE, SIDE)
  c.translate(SIDE / 2, SIDE / 2)
  c.rotate(tilt)
  c.font = 'bold 98px sans-serif'
  c.textAlign = 'center'
  c.textBaseline = 'middle'
  c.lineJoin = 'round'
  c.lineWidth = 13
  c.strokeStyle = INK
  c.strokeText(ch, 2, 5, 108)
  c.strokeText(ch, 0, -2, 108)
  c.lineWidth = 8
  c.strokeStyle = '#FFFFFF'
  c.strokeText(ch, 0, -2, 108)
  c.fillStyle = color
  c.fillText(ch, 0, -2, 108)
  upload(gl, id, c, SIDE, SIDE)
}

// One extra sprite keeps a full 48-glyph page plus translation within the 72-sprite budget.
const CAPTION = 10 + PAGE
const CAPTION_WIDTH = 864
const CAPTION_HEIGHT = 120

function caption(gl: DanmakuGL, text: string): number {
  const c = surface(CAPTION_WIDTH, CAPTION_HEIGHT)
  c.font = 'bold 48px sans-serif'
  c.textAlign = 'center'
  c.textBaseline = 'middle'
  c.lineJoin = 'round'
  c.lineWidth = 6
  c.strokeStyle = '#FFF8DF'
  c.fillStyle = '#853956'
  const chars = Array.from(text)
  const split = c.measureText(text).width > CAPTION_WIDTH - 16 ? Math.ceil(chars.length / 2) : chars.length
  const rows = split < chars.length ? 2 : 1
  for (let i = 0; i < rows; i++) {
    const part = chars.slice(i * split, (i + 1) * split).join('')
    const y = (i + 0.5) * CAPTION_HEIGHT / rows
    c.strokeText(part, CAPTION_WIDTH / 2, y, CAPTION_WIDTH - 16)
    c.fillText(part, CAPTION_WIDTH / 2, y, CAPTION_WIDTH - 16)
  }
  upload(gl, CAPTION, c, CAPTION_WIDTH, CAPTION_HEIGHT)
  return rows
}

// Fixed slots: paper, four sweets, four stars, up to PAGE glyphs and one caption.
// Only sprite rectangles change between lyric cues.
export class CandyScene {
  private lines: CandyLine[]
  private positions: Float32Array = new Float32Array((PAGE + 24) * 5)
  private used: number = 0
  private palette: CandyPalette
  private shades: Set<number> = new Set()
  private aspect: number = 0
  private page: number = -1
  private cue: number = -1
  private captionRows: number = 0

  constructor(lines: CandyLine[], palette: CandyPalette = DEFAULT_CANDY) {
    this.palette = palette
    this.lines = lines
  }

  reset(): void {
    this.shades.clear()
    this.aspect = 0
    this.cue = -1
    this.page = -1
  }

  private sprite(id: number, x: number, y: number, w: number, h: number): void {
    const list = this.positions
    list[this.used++] = SCENE_BASE + id
    list[this.used++] = x - w / 2
    list[this.used++] = y - h / 2
    list[this.used++] = w
    list[this.used++] = h
  }

  // Use playback time so a seek, pause or speed change lands on the same colour.
  private backdrop(gl: DanmakuGL, index: number, theme: number, ms: number): number {
    let step = STEPS
    if (index > 0) {
      const start = this.lines[index].start
      const duration = index + 1 < this.lines.length ? this.lines[index + 1].start - start : 1000
      const progress = Math.min(1, (ms - start) / Math.min(360, duration * 0.45))
      step = Math.round(STEPS * progress * progress * (3 - 2 * progress))
    }
    const id = BACKDROP + ((theme + 3) * STEPS + step) % (4 * STEPS)
    if (!this.shades.has(id)) {
      const from = this.palette.paper[(theme + 3) % 4]
      const to = this.palette.paper[theme]
      const rgba = new Uint8Array(4)
      for (let i = 0; i < 3; i++) {
        const shift = (2 - i) * 8
        const a = (from >> shift) & 255
        const b = (to >> shift) & 255
        rgba[i] = Math.round(a + (b - a) * step / STEPS)
      }
      rgba[3] = 255
      if (!gl.uploadSprite(id, 1, 1, rgba.buffer as ArrayBuffer)) {
        throw new Error('Candy colour upload failed')
      }
      this.shades.add(id)
    }
    return id
  }

  frame(gl: DanmakuGL, w: number, h: number, ms: number): Float32Array {
    const index = candyIndex(this.lines, ms)
    const theme = Math.max(index, 0) % 4
    const aspect = Math.max(1, Math.round(20 * w / h))
    if (!this.aspect) {
      gl.reserveScene()
      decorations(gl, this.palette.accents)
    }
    if (this.aspect !== aspect) {
      const scale = 896 / Math.max(w, h)
      paper(gl, Math.max(1, Math.round(w * scale)), Math.max(1, Math.round(h * scale)))
      this.aspect = aspect
    }
    this.used = 0
    this.sprite(this.backdrop(gl, index, theme, ms), w / 2, h / 2, w, h)
    this.sprite(1, w / 2, h / 2, w, h)
    const unit = Math.min(w, h)
    const t = ms / 1000
    for (let i = 0; i < 4; i++) {
      const size = unit * (i < 2 ? 0.29 : 0.18)
      const x = i === 0 ? 0.12 : i === 1 ? 0.88 : i === 2 ? 0.82 : 0.18
      const y = i === 0 ? 0.19 : i === 1 ? 0.81 : i === 2 ? 0.1 : 0.9
      this.sprite(2 + (i + theme) % 4, x * w, y * h + unit * 0.018 * Math.sin(t * 4 + i), size, size)
    }
    for (let i = 0; i < 17; i++) {
      const size = unit * (0.022 + 0.011 * Math.sin(4 * t + i))
      const y = (i % 2 ? 0.72 : 0.12) + 0.16 * ((i * 7 % 19) / 19) + 0.018 * Math.sin(t + i)
      this.sprite(6 + i % 4, w * ((i * 11 % 19 + 1) / 20), y * h, size, size)
    }
    if (index >= 0 && this.lines[index].chars.length) {
      this.text(gl, index, ms, w, h)
    }
    return this.positions.subarray(0, this.used)
  }

  private text(gl: DanmakuGL, index: number, ms: number, w: number, h: number): void {
    const line = this.lines[index]
    const length = line.chars.length
    const age = ms - line.start
    const duration = index + 1 < this.lines.length ? this.lines[index + 1].start - line.start :
      Math.max(6000, line.times[length - 1] + 2000)
    if (age >= duration) {
      return
    }
    const timed = line.times[length - 1] > 0
    const pages = Math.ceil(length / PAGE)
    let page = 0
    while (page + 1 < pages && age >= (timed ? line.times[(page + 1) * PAGE] :
      duration * (page + 1) / pages)) {
      page++
    }
    const first = page * PAGE
    const count = Math.min(PAGE, length - first)
    if (this.cue !== index) {
      this.captionRows = line.translation ? caption(gl, line.translation) : 0
    }
    if (this.cue !== index || this.page !== page) {
      for (let i = 0; i < count; i++) {
        const color = this.palette.accents[(index + (i >= count / 2 ? 1 : 0)) % 4]
        letter(gl, 10 + i, line.chars[first + i], color, 0.065 * Math.sin(i * 3 + 1) - 0.04)
      }
      this.cue = index
      this.page = page
    }
    const mainHeight = this.captionRows ? 0.32 : 0.46
    const phase = (index + page) % 4
    const lift = phase < 2 ? -0.065 : 0.055
    const center = h * ((this.captionRows ? 0.425 : 0.5) + lift)
    let rows = 1
    let size = 0
    for (let r = 1; r <= Math.min(8, count); r++) {
      const step = Math.min(w * 0.72 / Math.ceil(count / r), h * mainHeight / r, Math.min(w, h) * 0.29)
      if (step > size) {
        size = step
        rows = r
      }
    }
    const columns = Math.ceil(count / rows)
    const offset = Math.min(w * 0.16, (w * 0.86 - columns * size) / 2)
    const cx = w / 2 + (phase % 2 ? offset : -offset)
    const exit = timed ? 0 : Math.max(0, 1 - (duration - age) / Math.min(260, duration * 0.12))
    for (let i = 0; i < count; i++) {
      const elapsed = age - (timed ? line.times[first + i] : duration * page / pages)
      if (elapsed < 0) {
        continue
      }
      const row = Math.floor(i / columns)
      const col = i % columns - (Math.min(columns, count - row * columns) - 1) / 2
      const bounce = timed ? 1 : 1 - 0.16 * Math.exp(-elapsed / 102) * Math.cos(elapsed / 74)
      const side = size * 1.13 * bounce
      const x = cx + col * size
      const y = center + (row - (rows - 1) / 2) * size - col * size * 0.055 +
        size * (0.05 * Math.sin(ms / 150 - i) + 0.55 * (1 - bounce)) - exit * exit * h
      this.sprite(10 + i, x, y, side, side)
    }
    if (this.captionRows) {
      const scale = Math.min(w * 0.72 / CAPTION_WIDTH, h * 0.14 / CAPTION_HEIGHT, size * 0.65 / 48)
      const y = h * (0.675 + lift + 0.038 * Math.exp(-age / 110) - exit * exit)
      this.sprite(CAPTION, Math.max(w * 0.42, Math.min(cx, w * 0.58)), y, CAPTION_WIDTH * scale, CAPTION_HEIGHT * scale)
    }
  }
}
