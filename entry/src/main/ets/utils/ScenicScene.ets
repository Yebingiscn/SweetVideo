import { candyIndex, CandyLine } from './CandyLyrics'
import { CandyPalette } from './CandyPalette'
import { DanmakuGL, SCENE_BASE } from './DanmakuGL'
import { lyricCanvas, lyricTexture, Scenery, scenicAssets, titleSeal } from './LyricScenery'

const PAGE_SIZE = 48
const GLYPH = 144

interface Placement {
  x: number
  y: number
}

// All three themes share the same playback clock, text layout and GL texture budget.
export class ScenicScene {
  private lines: CandyLine[]
  private theme: Scenery
  private palette: CandyPalette
  private title: string
  private sealSize: number[] = []
  private positions = new Float32Array(72 * 5)
  private used: number = 0
  private ready: boolean = false
  private cue: number = -1
  private page: number = -1
  private widths: number[] = []
  private layout: Placement[] = []
  private size: number = 0
  private viewWidth: number = 0
  private viewHeight: number = 0
  private vertical: boolean = false
  private captionX: number = 0
  private captionY: number = 0
  private captionRows: number = 1
  private captionWidth: number = 864

  constructor(lines: CandyLine[], theme: Scenery, palette: CandyPalette, title: string = '') {
    this.title = title.trim()
    this.lines = lines
    this.theme = theme
    this.palette = palette
  }

  reset(): void {
    this.ready = false
    this.cue = -1
    this.page = -1
  }

  private sprite(id: number, x: number, y: number, w: number, h: number): void {
    const p = this.positions
    p[this.used++] = SCENE_BASE + id
    p[this.used++] = x - w / 2
    p[this.used++] = y - h / 2
    p[this.used++] = w
    p[this.used++] = h
  }

  frame(gl: DanmakuGL, w: number, h: number, ms: number): Float32Array {
    if (!this.ready) {
      gl.reserveScene()
      scenicAssets(gl, this.theme, this.palette)
      if (this.theme === Scenery.Ink && this.title) {
        this.sealSize = titleSeal(gl, this.title)
      }
      this.ready = true
    }
    this.used = 0
    const t = ms / 1000
    const unit = Math.min(w, h)
    this.sprite(1, w / 2, h / 2, w, h)
    if (this.theme === Scenery.Stars) {
      this.sprite(2, w * 0.79, h * 0.19 + Math.sin(t * 0.4) * unit * 0.012, unit * 0.35, unit * 0.35)
      for (let i = 0; i < 19; i++) {
        const size = unit * (0.023 + 0.014 * Math.sin(t * (1 + i % 3) + i * 3.6))
        this.sprite(3, w * (0.05 + (i * 0.618 % 0.9)), h * (0.06 + (i * 0.317 % 0.69)) +
          unit * 0.016 * Math.sin(t * 0.5 + i), size, size)
      }
      const flight = (t + 0.3) % 6.4
      if (flight < 1.65) {
        this.sprite(4, w * (1.3 - flight), h * (0.02 + flight * 0.27), unit * 0.38, unit * 0.14)
      }
    } else if (this.theme === Scenery.Ink) {
      this.sprite(2, w * 0.81, h * 0.22, unit * 0.18, unit * 0.18)
      if (this.sealSize.length) {
        const scale = unit * Math.min(0.00082, 0.115 / this.sealSize[0], 0.27 / this.sealSize[1])
        const sw = this.sealSize[0] * scale
        const sh = this.sealSize[1] * scale
        this.sprite(4, w * 0.94 - sw / 2, h * 0.81 - sh / 2, sw, sh)
      }
      for (let i = 0; i < 9; i++) {
        const phase = (i * 0.381 + t * (0.04 + (i % 3) * 0.013)) % 1
        const x = (i % 2 ? 0.82 : 0.13) + 0.095 * Math.sin(phase * 8 + i)
        const size = unit * (0.011 + 0.01 * (i % 3))
        this.sprite(3, x * w, (phase * 1.1 - 0.05) * h, size, size * (0.55 + 0.36 * Math.cos(t + i)))
      }
    } else {
      for (let i = 0; i < 3; i++) {
        const phase = i * 2.094 + t * 0.34
        this.sprite(2 + i, w * (0.5 + 0.45 * Math.cos(phase)), h * (0.5 + 0.54 * Math.sin(phase)),
          w * 1.55, h * 1.65)
      }
      this.sprite(5, w * (0.5 + 0.13 * Math.cos(t * 0.31)), h * (0.82 + 0.08 * Math.sin(t * 0.54)),
        w * 1.38, h * 0.62)
      this.sprite(5, w * (0.5 - 0.19 * Math.sin(t * 0.22)), h * (0.08 + 0.05 * Math.cos(t * 0.4)),
        w * 1.6, h * 0.48)
    }
    const index = candyIndex(this.lines, ms)
    if (index >= 0 && this.lines[index].chars.length) {
      this.text(gl, index, ms, w, h)
    }
    return this.positions.subarray(0, this.used)
  }

  private prepare(gl: DanmakuGL, line: CandyLine, first: number, count: number): void {
    const ink = this.theme === Scenery.Ink
    const glow = this.theme === Scenery.Glow
    this.widths = []
    for (let i = 0; i < count; i++) {
      const ch = line.chars[first + i]
      const c = lyricCanvas(GLYPH, GLYPH)
      c.font = ink ? '100px serif' : glow ? 'bold 100px sans-serif' : '94px sans-serif'
      c.textAlign = 'center'
      c.textBaseline = 'middle'
      this.widths.push(Math.max(0.32, Math.min(1.1, c.measureText(ch).width / 100)) + (glow ? 0.025 : 0.09))
      c.shadowColor = ink ? 'rgba(63,64,52,0.24)' : glow ? '#191536' : '#8CBFFF'
      c.shadowBlur = ink ? 3 : 12
      c.shadowOffsetY = glow ? 4 : 0
      c.fillStyle = ink ? '#152D2C' : '#FFFCF1'
      c.fillText(ch, 72, 72, 112)
      lyricTexture(gl, 10 + i, c, GLYPH, GLYPH)
    }
    this.vertical = ink && count <= 18 && !/[A-Za-z0-9]/.test(line.chars.join(''))
    if (line.translation) {
      const c = lyricCanvas(864, 120)
      c.font = ink ? '44px serif' : '44px sans-serif'
      c.textBaseline = 'middle'
      c.textAlign = 'center'
      c.fillStyle = ink ? '#253B38' : '#FAF8FF'
      c.shadowColor = ink ? '#FFF7E4' : '#171934'
      c.shadowBlur = 6
      const chars = Array.from(line.translation)
      this.captionWidth = Math.min(864, c.measureText(line.translation).width + 26)
      const rows = this.captionWidth > 860 ? 2 : 1
      this.captionRows = rows
      const step = Math.ceil(chars.length / rows)
      for (let i = 0; i < rows; i++) {
        c.fillText(chars.slice(i * step, (i + 1) * step).join(''), 432, 120 * (i + 0.5) / rows, 838)
      }
      lyricTexture(gl, 58, c, 864, 120)
    }
  }

  private arrange(w: number, h: number, bilingual: boolean): void {
    this.layout = []
    const count = this.widths.length
    const unit = Math.min(w, h)
    // Derive the composition from the cue so seeking and resizing are repeatable.
    const phase = (this.cue + this.page) % 4
    const stars = this.theme === Scenery.Stars
    const ink = this.theme === Scenery.Ink
    const anchor = ink ? [0.32, 0.55, 0.39, 0.59][phase] :
      stars ? [0.30, 0.66, 0.39, 0.58][phase] : [0.26, 0.74, 0.64, 0.34][phase]
    const level = ink ? [0.45, 0.51, 0.48, 0.43][phase] :
      stars ? [0.36, 0.55, 0.51, 0.45][phase] : [0.39, 0.58, 0.42, 0.56][phase]
    let cy = h * level - (bilingual ? unit * 0.06 : 0)
    if (this.vertical) {
      const columns = Math.ceil(count / 6)
      const rows = Math.ceil(count / columns)
      this.size = Math.min(unit * 0.16, w * 0.50 / (columns * 1.3), h * (bilingual ? 0.52 : 0.64) / (rows * 1.08))
      const half = columns * this.size * 0.65
      this.captionX = Math.max(w * 0.11 + half, Math.min(w * anchor, w * 0.71 - half))
      this.captionY = cy + rows * this.size * 0.54 + unit * 0.085
      for (let i = 0; i < count; i++) {
        const col = Math.floor(i / rows)
        this.layout.push({
          x: this.captionX + ((columns - 1) / 2 - col) * this.size * 1.3,
          y: cy + (i % rows - (rows - 1) / 2) * this.size * 1.08
        })
      }
      return
    }
    // Keep the first phrase to the left of the crescent, and reserve the seal's edge.
    const span = stars && phase === 0 ? 0.57 : ink ? 0.69 : 0.78
    let perRow = count
    this.size = 0
    for (let rows = 1; rows <= Math.min(8, count); rows++) {
      const step = Math.ceil(count / rows)
      let widest = 0
      let width = 0
      for (let i = 0; i < count; i++) {
        if (i % step === 0) {
          width = 0
        }
        width += this.widths[i]
        widest = Math.max(widest, width)
      }
      const size = Math.min(unit * 0.17, w * span / widest, h * (bilingual ? 0.36 : 0.45) / (rows * 1.2))
      if (size > this.size) {
        this.size = size
        perRow = step
      }
    }
    const rows = Math.ceil(count / perRow)
    let blockWidth = 0
    let rowWidth = 0
    for (let i = 0; i < count; i++) {
      if (i % perRow === 0) {
        rowWidth = 0
      }
      rowWidth += this.widths[i] * this.size
      blockWidth = Math.max(blockWidth, rowWidth)
    }
    const margin = w * 0.09 + blockWidth / 2
    const right = ink ? w * 0.80 : stars && phase === 0 ? w * 0.67 : w * 0.91
    this.captionX = Math.max(margin, Math.min(w * anchor, right - blockWidth / 2))
    if (stars && this.captionX + blockWidth / 2 > w * 0.69) {
      cy = Math.max(cy, h * 0.31 + rows * this.size * 0.6 + (rows === 1 ? this.size * 0.22 : 0))
    }
    this.captionY = cy + rows * this.size * 0.6 + unit * 0.085
    for (let row = 0; row < rows; row++) {
      const start = row * perRow
      const end = Math.min(start + perRow, count)
      let x = this.captionX
      for (let i = start; i < end; i++) {
        x -= this.widths[i] * this.size / 2
      }
      for (let i = start; i < end; i++) {
        const advance = this.widths[i] * this.size
        const rise = stars ? ((i - start + 0.5) / (end - start) - 0.5) * this.size * (rows === 1 ? 0.64 : 0.24) : 0
        this.layout.push({ x: x + advance / 2, y: cy + (row - (rows - 1) / 2) * this.size * 1.2 - rise })
        x += advance
      }
    }
  }

  private text(gl: DanmakuGL, index: number, ms: number, w: number, h: number): void {
    const line = this.lines[index]
    const age = ms - line.start
    const length = line.chars.length
    const duration = index + 1 < this.lines.length ? this.lines[index + 1].start - line.start :
      Math.max(6000, line.times[length - 1] + 2000)
    if (age >= duration) {
      return
    }
    const timed = line.times[length - 1] > 0
    const pages = Math.ceil(length / PAGE_SIZE)
    let page = 0
    while (page + 1 < pages && age >= (timed ? line.times[(page + 1) * PAGE_SIZE] :
      duration * (page + 1) / pages)) {
      page++
    }
    const first = page * PAGE_SIZE
    const count = Math.min(PAGE_SIZE, length - first)
    const changed = index !== this.cue || page !== this.page
    if (changed) {
      this.prepare(gl, line, first, count)
      this.cue = index
      this.page = page
    }
    if (changed || this.viewWidth !== w || this.viewHeight !== h) {
      this.arrange(w, h, !!line.translation)
      this.viewWidth = w
      this.viewHeight = h
    }
    const exit = timed ? 0 : Math.max(0, 1 - (duration - age) / Math.min(290, duration * 0.14))
    // Scale glyphs independently of line breaks, caption metrics and scene placement.
    const glyphScale = this.theme === Scenery.Ink || this.theme === Scenery.Stars ? 0.85 : 1
    const pageAge = age - (timed ? line.times[first] : duration * page / pages)
    for (let i = 0; i < count; i++) {
      const elapsed = timed ? age - line.times[first + i] : pageAge
      if (elapsed < 0) {
        continue
      }
      const enter = timed ? 0 : Math.pow(Math.max(0, 1 - elapsed / Math.min(360, duration * 0.28)), 3)
      const pos = this.layout[i]
      let x = pos.x
      let y = pos.y
      let zoom = 1
      if (this.theme === Scenery.Stars) {
        zoom = 1 - enter * 0.12 + 0.018 * Math.sin(ms / 490 + i * 0.5)
        y += this.size * (enter * 0.5 + 0.045 * Math.sin(ms / 650 + i * 0.45))
      } else if (this.theme === Scenery.Ink) {
        zoom = 1 - enter * 0.12
        x += this.size * enter * 0.23
      } else {
        zoom = 1 - enter * 0.32
        x += (index % 2 ? -1 : 1) * w * 0.45 * enter
        y += this.size * 0.025 * Math.sin(ms / 450 + i * 0.35)
      }
      const size = zoom * this.size * 1.44 * glyphScale * (1 - 0.12 * exit * exit)
      if (size > 0) {
        this.sprite(10 + i, x, y, size, size)
      }
    }
    if (line.translation) {
      const edge = this.theme === Scenery.Ink ? 0.80 : 0.92
      const scale = Math.min(w * (edge - 0.17) / this.captionWidth, Math.min(w, h) * 0.055 / 44,
        this.size * 0.62 / 44) * (1 - exit * exit)
      const inset = w * 0.08 + this.captionWidth * scale / 2
      const x = Math.max(inset, Math.min(this.captionX, w * (edge + 0.08) - inset))
      this.sprite(58, x, this.captionY + (this.captionRows - 1) * 30 * scale, 864 * scale, 120 * scale)
    }
  }
}
