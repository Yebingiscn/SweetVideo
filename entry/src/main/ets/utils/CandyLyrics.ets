export interface CandyLine {
  start: number
  chars: string[]
  times: number[]
  translation?: string
  section?: string
  estimateSpan?: number
}

function millis(m: string, s: string, fraction: string): number {
  return Number(m) * 60000 + Number(s) * 1000 + Number(((fraction || '') + '000').slice(0, 3))
}

// An untimed section header applies to later timed rows, including repeated timestamps.
function sectionLabel(text: string): string {
  const match =
    /^\[(A|B|v1|v2|男声?|女声?|合|合唱|全体|全员|齐唱|全体合唱|副歌|chorus|duet|group|all|A\+B|主歌|verse)\]$/i.exec(
      text)
  return match ? match[1] : ''
}

// Enhanced LRC uses absolute <mm:ss.xx> markers. Repeated line tags share relative timings.
function parseTrack(source: string, estimate: boolean, durationMs: number): CandyLine[] {
  const lines: CandyLine[] = []
  const adjustment = /\[offset:\s*([+-]?\d+)\]/i.exec(source)
  const offset = adjustment ? Number(adjustment[1]) : 0
  let hasText = false
  let section = ''
  for (const raw of source.split(/\r?\n/)) {
    const line = raw.trim()
    const tags = /\[(\d{1,3}):([0-5]\d)(?:[.:](\d{1,3}))?\]/g
    const starts: number[] = []
    let end = 0
    let tag = tags.exec(line)
    while (tag && tag.index === end && starts.length < 32) {
      starts.push(millis(tag[1], tag[2], tag[3]) - offset)
      end = tags.lastIndex
      tag = tags.exec(line)
    }
    if (!starts.length) {
      const label = sectionLabel(line)
      if (label) {
        section = label
      }
      continue
    }
    const body = line.slice(end).trim()
    const markers = /<(\d{1,3}):([0-5]\d)(?:[.:](\d{1,3}))?>/g
    const chars: string[] = []
    const times: number[] = []
    let cursor = 0
    let at = 0
    let marker = markers.exec(body)
    const ordinary = estimate && !marker
    while (true) {
      for (const ch of Array.from(body.slice(cursor, marker ? marker.index : body.length))) {
        chars.push(ch)
        times.push(at)
      }
      if (!marker) {
        break
      }
      cursor = markers.lastIndex
      at = Math.max(at, millis(marker[1], marker[2], marker[3]) - offset - starts[0])
      marker = markers.exec(body)
    }
    if (chars.length > 0) {
      hasText = true
    }
    for (const start of starts) {
      lines.push({
        start,
        chars,
        times,
        section,
        estimateSpan: ordinary ? 0 : undefined
      })
      section = ''
      if (lines.length > 5000) {
        return []
      }
    }
  }
  if (!hasText) {
    return []
  }
  if (estimate) {
    // Empty timestamps bound pauses. Bilingual rows sharing a start have the same end.
    const ordered = lines.slice().sort((a: CandyLine, b: CandyLine): number => b.start - a.start)
    let end = durationMs > 0 ? durationMs : Number.MAX_SAFE_INTEGER
    for (let i = 0; i < ordered.length; i++) {
      const line = ordered[i]
      if (i > 0 && ordered[i - 1].start > line.start) {
        end = Math.min(end, ordered[i - 1].start)
      }
      if (line.estimateSpan === 0) {
        line.estimateSpan = Math.max(0, end - line.start)
      }
    }
  }
  return lines
}

// Prefer a kana/Hangul original over its Chinese translation, then word timing.
// Ambiguous pairs keep file order.
function originalScore(line: CandyLine): number {
  const text = line.chars.join('')
  const script = /[\u3040-\u30ff\uac00-\ud7af]/.test(text) ? 4 :
    (/[a-zA-Z]/.test(text) && !/[\u3400-\u9fff]/.test(text) ? 1 : 0)
  return script + (line.times[line.times.length - 1] > 0 ? 2 : 0)
}

// Called only after choosing the original and removing chat singer labels.
// Punctuation stays with the preceding word and contributes a short pause.
function estimateWords(line: CandyLine): void {
  if (!line.estimateSpan || line.chars.length < 2 || line.chars.length > 1024) {
    return
  }
  const offsets: number[] = []
  let weight = 0
  let latin = 0
  let pause = 0
  let last = 0
  for (const ch of line.chars) {
    const word = /[a-zA-ZÀ-ÿ0-9]/.test(ch)
    if (/[\s，。！？、；：,.!?;:…“”‘’「」()（）—-]/.test(ch)) {
      if (/[，。！？、；：,.!?;:…]/.test(ch)) {
        pause = 0.65
      }
      latin = 0
    } else if (word && latin > 0) {
      if (latin < 8) {
        weight += 0.2
      }
      latin++
    } else {
      weight += pause
      pause = 0
      last = weight
      weight++
      latin = word ? 1 : 0
    }
    offsets.push(last)
  }
  if (!last) {
    return
  }
  const span = Math.min(line.estimateSpan * 0.88, Math.max(1200, weight * 500))
  // Repeated LRC timestamps can reference the same original timing array.
  line.times = offsets.map((value: number): number => Math.round(span * value / weight))
}

export function mergeCues(lines: CandyLine[]): CandyLine[] {
  lines.sort((a: CandyLine, b: CandyLine): number => a.start - b.start)
  const result: CandyLine[] = []
  for (let i = 0; i < lines.length; ) {
    const start = lines[i].start
    const unique = new Map<string, CandyLine>()
    while (i < lines.length && lines[i].start === start) {
      const line = lines[i++]
      const text = line.chars.join('').trim()
      if (!text) {
        continue
      }
      const previous = unique.get(text)
      if (!previous || originalScore(line) > originalScore(previous)) {
        unique.set(text, line)
      }
    }
    const group = Array.from(unique.values())
    if (!group.length) {
      result.push({ start, chars: [], times: [] })
      continue
    }
    if (group.length > 1) {
      group.sort((a: CandyLine, b: CandyLine): number => originalScore(b) - originalScore(a))
      const chinese = group.find((line: CandyLine): boolean =>
      line !== group[0] && /[\u3400-\u9fff]/.test(line.chars.join('')))
      group[0].translation = (chinese ?? group[1]).chars.join('')
    }
    estimateWords(group[0])
    result.push(group[0])
  }
  return result
}

export function parseCandyLyrics(source: string, extra: string[] = [], durationMs: number = 0,
  chat: boolean = false, estimate: boolean = false): CandyLine[] {
  let timed: CandyLine[] = []
  const plain: CandyLine[][] = []
  for (const text of [source].concat(extra)) {
    const track = parseTrack(text, estimate, durationMs)
    if (track.length) {
      timed = timed.concat(track)
    } else if (durationMs > 0) {
      const rows = estimateCandyLines(text, durationMs)
      if (rows.length) {
        plain.push(rows)
      }
    }
  }
  if (!plain.length) {
    return chat ? timed : mergeCues(timed)
  }
  if (!timed.length) {
    timed = plain.shift()!
  }
  // Align untimed tags only when the number of non-empty cues agrees.
  const starts = Array.from(new Set(timed.filter((line: CandyLine): boolean => line.chars.length > 0)
    .map((line: CandyLine): number => line.start))).sort((a: number, b: number): number => a - b)
  for (const rows of plain) {
    if (rows.length !== starts.length + 1) {
      continue
    }
    for (let i = 0; i < starts.length; i++) {
      rows[i].start = starts[i]
      timed.push(rows[i])
    }
  }
  return chat ? timed : mergeCues(timed)
}

export function candyIndex(lines: CandyLine[], ms: number): number {
  let lo = 0
  let hi = lines.length
  while (lo < hi) {
    const mid = (lo + hi) >> 1
    if (lines[mid].start <= ms) {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  return lo - 1
}

// Plain text tags contain no vocal timing. Spread non-empty lines across the track.
export function estimateCandyLines(text: string, durationMs: number): CandyLine[] {
  if (!Number.isFinite(durationMs) || durationMs <= 0) {
    return []
  }
  const raw = text.split(/[\r\n]+/).map((row: string): string => row.trim())
    .filter((row: string): boolean => row.length > 0 && !/^\[(ar|ti|al|by|offset|re|ve):.*\]$/i.test(row))
  const rows: string[] = []
  const sections: string[] = []
  let section = ''
  for (const row of raw) {
    const label = sectionLabel(row)
    if (label) {
      section = label
      continue
    }
    rows.push(row)
    sections.push(section)
    section = ''
  }
  if (!rows.length || rows.length > 5000) {
    return []
  }
  const lines: CandyLine[] = []
  for (let i = 0; i < rows.length; i++) {
    const chars = Array.from(rows[i])
    lines.push({
      start: Math.round(durationMs * i / rows.length),
      chars,
      section: sections[i],
      times: new Array<number>(chars.length).fill(0)
    })
  }
  lines.push({ start: durationMs, chars: [], times: [] })
  return lines
}
