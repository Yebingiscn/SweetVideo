import { LengthMetricsUnit } from '@kit.ArkUI'
import { candyIndex, CandyLine } from './CandyLyrics'
import { chatBackdrop, COVER_EDGE, LyricCover } from './CandyCover'
import { CandyPalette } from './CandyPalette'
import { ChatMessage, chatMessages, ChatSide } from './ChatLyrics'
import { DanmakuGL, SCENE_BASE } from './DanmakuGL'

const HISTORY = 6
const INK = '#252440'
const MAX_TEXT = 632

interface Bubble {
  visible: number
  index: number
  id: number
  width: number
  height: number
}

function canvas(w: number, h: number): OffscreenCanvasRenderingContext2D {
  return new OffscreenCanvasRenderingContext2D(w, h, new RenderingContextSettings(true), LengthMetricsUnit.PX)
}

function upload(gl: DanmakuGL, id: number, c: OffscreenCanvasRenderingContext2D, w: number, h: number): void {
  if (!gl.uploadSprite(id, w, h, c.getImageData(0, 0, w, h).data.buffer as ArrayBuffer)) {
    throw new Error('Chat texture upload failed')
  }
}

function tint(color: number): string {
  return '#' + color.toString(16).padStart(6, '0')
}

// The two end curves turn into tails independently for a shared chorus bubble.
function outline(c: OffscreenCanvasRenderingContext2D, w: number, h: number, side: ChatSide): void {
  const l = 24
  const r = w - 24
  const b = h - 15
  c.beginPath()
  c.moveTo(l + 36, 5)
  c.lineTo(r - 36, 5)
  c.quadraticCurveTo(r, 5, r, 41)
  c.lineTo(r, b - 36)
  if (side === ChatSide.Right || side === ChatSide.Both) {
    c.quadraticCurveTo(r, b - 10, w - 4, b)
    c.quadraticCurveTo(r + 4, b + 2, r - 10, b - 8)
    c.quadraticCurveTo(r - 16, b, r - 36, b)
  } else {
    c.quadraticCurveTo(r, b, r - 36, b)
  }
  c.lineTo(l + 36, b)
  if (side === ChatSide.Left || side === ChatSide.Both) {
    c.quadraticCurveTo(l + 16, b, l + 10, b - 8)
    c.quadraticCurveTo(l - 4, b + 2, 4, b)
    c.quadraticCurveTo(l, b - 10, l, b - 36)
  } else {
    c.quadraticCurveTo(l, b, l, b - 36)
  }
  c.lineTo(l, 41)
  c.quadraticCurveTo(l, 5, l + 36, 5)
  c.closePath()
}

// Keep the secondary voice lighter so adjacent hues are still distinguishable.
function bubbleTint(color: number, white: number): string {
  const channel = (shift: number): number => {
    const value = (color >> shift) & 255
    return Math.round(value + (255 - value) * white)
  }
  return tint((channel(16) << 16) | (channel(8) << 8) | channel(0))
}

function bubbleBody(c: OffscreenCanvasRenderingContext2D, w: number, h: number, side: ChatSide,
  palette: CandyPalette): void {
  c.save()
  c.translate(0, 6)
  outline(c, w, h, side)
  c.fillStyle = 'rgba(34,32,75,0.10)'
  c.fill()
  c.restore()
  outline(c, w, h, side)
  const left = bubbleTint(palette.paper[1], 0.42)
  const right = bubbleTint(palette.paper[0], 0.12)
  if (side === ChatSide.Credit) {
    c.fillStyle = 'rgba(255,255,255,0.9)'
  } else if (side === ChatSide.Both) {
    const gradient = c.createLinearGradient(0, 0, w, 0)
    gradient.addColorStop(0, left)
    gradient.addColorStop(1, right)
    c.fillStyle = gradient
  } else {
    c.fillStyle = side === ChatSide.Left ? left : right
  }
  c.fill()
  c.strokeStyle = 'rgba(255,255,255,0.82)'
  c.lineWidth = 2
  c.stroke()
}

function fallbackBackground(gl: DanmakuGL, palette: CandyPalette): void {
  const bg = canvas(320, 320)
  const sky = bg.createLinearGradient(0, 0, 280, 320)
  sky.addColorStop(0, tint(palette.paper[1]))
  sky.addColorStop(0.5, '#E6E8FA')
  sky.addColorStop(1, tint(palette.paper[0]))
  bg.fillStyle = sky
  bg.fillRect(0, 0, 320, 320)
  bg.fillStyle = 'rgba(255,255,255,0.57)'
  bg.fillRect(0, 0, 320, 320)
  upload(gl, 1, bg, 320, 320)
}

function wrap(c: OffscreenCanvasRenderingContext2D, text: string, limit: number): string[] {
  const chars = Array.from(text)
  if (!chars.length) {
    return []
  }
  const rows = Math.min(limit, Math.max(1, Math.ceil(c.measureText(text).width / MAX_TEXT)))
  const step = Math.ceil(chars.length / rows)
  const parts: string[] = []
  for (let i = 0; i < chars.length; i += step) {
    parts.push(chars.slice(i, i + step).join('').trim())
  }
  return parts
}

function nameBadge(gl: DanmakuGL, id: number, name: string, color: number): void {
  const c = canvas(112, 112)
  c.beginPath()
  c.arc(56, 56, 52, 0, Math.PI * 2)
  c.fillStyle = bubbleTint(color, 0.28)
  c.fill()
  c.strokeStyle = '#FFFFFF'
  c.lineWidth = 5
  c.stroke()
  const characters = Array.from(name.trim())
  const words = name.trim().split(/\s+/)
  let label = name.trim()
  if (characters.length > 4) {
    label = words.length > 1 ? words.slice(0, 2).map((word: string): string => Array.from(word)[0]).join('') :
      characters.slice(0, 2).join('')
    label = label.toUpperCase()
  }
  c.fillStyle = INK
  c.textBaseline = 'middle'
  c.textAlign = 'center'
  if (characters.length === 4 && /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/.test(label)) {
    c.font = 'bold 32px sans-serif'
    c.fillText(characters.slice(0, 2).join(''), 56, 39, 70)
    c.fillText(characters.slice(2).join(''), 56, 73, 70)
  } else {
    c.font = characters.length === 1 ? 'bold 54px sans-serif' : 'bold 40px sans-serif'
    c.fillText(label, 56, 56, 84)
  }
  upload(gl, id, c, 112, 112)
}

function renderBubble(gl: DanmakuGL, measure: OffscreenCanvasRenderingContext2D, line: ChatMessage,
  index: number, palette: CandyPalette, visible: number): Bubble {
  measure.font = 'bold 46px sans-serif'
  const main = wrap(measure, line.chars.join(''), 3)
  let width = 82
  for (const row of main) {
    width = Math.max(width, measure.measureText(row).width)
  }
  measure.font = '30px sans-serif'
  const sub = wrap(measure, line.translation ?? '', 2)
  for (const row of sub) {
    width = Math.max(width, measure.measureText(row).width)
  }
  const w = Math.ceil(Math.min(width, MAX_TEXT)) + 124
  const h = 76 + main.length * 58 + sub.length * 38 + (sub.length ? 8 : 0)
  const c = canvas(w, h)
  bubbleBody(c, w, h, line.side, palette)
  const centered = line.side === ChatSide.Both || line.side === ChatSide.Credit
  const x = centered ? w / 2 : 62
  c.textBaseline = 'middle'
  c.textAlign = centered ? 'center' : 'left'
  c.font = 'bold 46px sans-serif'
  c.fillStyle = INK
  // Layout uses the entire message so the bubble and wrapped rows never jump.
  const step = Math.ceil(line.chars.length / main.length)
  for (let i = 0; i < main.length; i++) {
    const start = i * step
    if (start >= visible) {
      break
    }
    const fullWidth = c.measureText(main[i]).width
    const ratio = Math.min(1, (w - 124) / Math.max(1, fullWidth))
    const part = line.chars.slice(start, Math.min(visible, start + step)).join('').trim()
    c.save()
    c.textAlign = 'left'
    c.translate(centered ? x - fullWidth * ratio / 2 : x, 58 + 58 * i)
    c.scale(ratio, 1)
    c.fillText(part, 0, 0)
    c.restore()
  }
  c.font = '30px sans-serif'
  c.fillStyle = 'rgba(37,36,64,0.86)'
  for (let i = 0; i < sub.length; i++) {
    c.fillText(sub[i], x, 56 + 58 * main.length + i * 38, w - 124)
  }
  const id = 10 + index % HISTORY
  upload(gl, id, c, w, h)
  return {
    index,
    id,
    width: w,
    height: h,
    visible
  }
}

export class ChatScene {
  private messages: ChatMessage[]
  private palette: CandyPalette
  private cover: LyricCover
  private coverAspect: number = 0
  private measure = canvas(1, 1)
  private cache: Map<number, Bubble> = new Map()
  private positions: Float32Array = new Float32Array(32 * 5)
  private used: number = 0
  private ready: boolean = false
  private badges: Map<number, string> = new Map()

  constructor(lines: CandyLine[], cover: LyricCover, artist: string = '') {
    this.messages = chatMessages(lines, artist)
    this.cover = cover
    this.palette = cover.palette
  }

  reset(): void {
    this.ready = false
    this.cache.clear()
    this.badges.clear()
  }

  private sprite(id: number, x: number, y: number, w: number, h: number): void {
    const p = this.positions
    p[this.used++] = SCENE_BASE + id
    p[this.used++] = x - w / 2
    p[this.used++] = y - h / 2
    p[this.used++] = w
    p[this.used++] = h
  }

  private badge(gl: DanmakuGL, slot: number, right: boolean, name: string, x: number, y: number, size: number): void {
    const id = 20 + slot * 2 + (right ? 1 : 0)
    if (this.badges.get(id) !== name) {
      nameBadge(gl, id, name, this.palette.paper[right ? 0 : 1])
      this.badges.set(id, name)
    }
    this.sprite(id, x, y, size, size)
  }

  frame(gl: DanmakuGL, w: number, h: number, ms: number): Float32Array {
    if (!this.ready) {
      gl.reserveScene()
      const pixels = chatBackdrop(this.cover)
      if (pixels && gl.uploadSprite(1, COVER_EDGE, COVER_EDGE, pixels)) {
        this.coverAspect = this.cover.aspect || 1
      } else {
        this.coverAspect = 0
        fallbackBackground(gl, this.palette)
      }
      this.ready = true
    }
    this.used = 0
    // Centre crop like ImageFit.Cover. Rotation only changes the quad, not its texture.
    const aspect = this.coverAspect || w / h
    this.sprite(1, w / 2, h / 2, Math.max(w, h * aspect), Math.max(h, w / aspect))
    const active = candyIndex(this.messages, ms)
    const scale = Math.min(w / 1040, h / 810)
    const left = Math.max(0.05 * w, (w - 1270 * scale) / 2)
    const gutter = 90 * scale
    const right = w - left
    let bottom = h * 0.79
    for (let i = active; i >= Math.max(0, active - HISTORY + 1) && bottom > 0; i--) {
      const line = this.messages[i]
      const slot = i % HISTORY
      const age = ms - line.start
      let visible = line.chars.length
      // Both embedded and estimated timings are relative to the message start.
      if (age < line.times[visible - 1]) {
        let lo = 0
        while (lo < visible) {
          const mid = (lo + visible) >> 1
          if (line.times[mid] <= age) {
            lo = mid + 1
          } else {
            visible = mid
          }
        }
      }
      let bubble = this.cache.get(slot)
      if (!bubble || bubble.index !== i || bubble.visible !== visible) {
        bubble = renderBubble(gl, this.measure, line, i, this.palette, visible)
        this.cache.set(slot, bubble)
      }
      const width = bubble.width * scale
      const height = bubble.height * scale
      const gap = 20 * scale
      const duration = i + 1 < this.messages.length ? this.messages[i + 1].start - line.start : 3000
      const phase = i === active ? Math.min(1, age / Math.min(460, duration * 0.65)) : 1
      const ease = 1 - Math.pow(1 - phase, 3)
      if (i === active && i > 0) {
        bottom += (1 - ease) * (height + gap)
      }
      const both = line.side === ChatSide.Both
      const offset = width / 2 + (line.singer ? gutter : 0)
      const centered = both || line.side === ChatSide.Credit
      const x = centered ? w / 2 : line.side === ChatSide.Left ? left + offset : right - offset
      const y = bottom - height / 2
      const badgeY = bottom - 52 * scale
      const badgeSize = 82 * scale
      if (both) {
        const merge = Math.min(1, phase / 0.48)
        const distance = (w / 2 - left - badgeSize / 2) * (1 - merge) + (width / 2 + 44 * scale) * merge
        if (line.singer) {
          this.badge(gl, slot, false, line.singer, x - distance, badgeY, badgeSize)
        }
        if (line.partner) {
          this.badge(gl, slot, true, line.partner, x + distance, badgeY, badgeSize)
        }
      } else if (line.singer && !centered) {
        const onRight = line.side === ChatSide.Right
        this.badge(gl, slot, onRight, line.singer, onRight ? right - badgeSize / 2 : left + badgeSize / 2,
          badgeY, badgeSize)
      }
      const zoom = line.times[line.times.length - 1] > 0 ? 1 : 0.9 + 0.1 * ease
      if (visible > 0) {
        const anchor = centered ? x : line.side === ChatSide.Left ? x - width / 2 : x + width / 2
        this.sprite(bubble.id, anchor + (x - anchor) * zoom, y, width * zoom, height * zoom)
      }
      bottom -= height + gap
    }
    return this.positions.subarray(0, this.used)
  }
}
