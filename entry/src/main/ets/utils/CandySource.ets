import { fileIo as fs } from '@kit.CoreFileKit'
import { createThumbnailExtractor, getMediaInfo, releaseThumbnailExtractor } from 'libmpvnative.so'
import { salmonLogger } from 'salmonlogger'
import { CandyLine, parseCandyLyrics } from './CandyLyrics'
import TextEncodingUtil from './TextEncodingUtil'

const TAG = 'CandyLyrics'

export interface LyricSource {
  lines: CandyLine[]
  artist: string
}

export async function loadCandyLyrics(uri: string, cancelled: () => boolean, chat: boolean = false,
  estimate: boolean = false): Promise<LyricSource | undefined> {
  if (!uri.startsWith('file://') && !uri.startsWith('/')) {
    salmonLogger.addLog(TAG, '当前来源不支持本地歌词探测', false)
    return undefined
  }
  if (cancelled()) {
    return undefined
  }
  let extractor: number | undefined = undefined
  try {
    const file = await fs.open(uri, fs.OpenMode.READ_ONLY)
    try {
      if (cancelled()) {
        return undefined
      }
      extractor = createThumbnailExtractor(file.fd)
    } finally {
      await fs.close(file)
    }
    if (cancelled()) {
      return undefined
    }
    const info = await getMediaInfo(extractor, true)
    if (cancelled()) {
      return undefined
    }
    const text = TextEncodingUtil.decodeMetadata(info.lyricsData)
    const extra: string[] = []
    for (const buffer of info.additionalLyricsData ?? []) {
      const track = TextEncodingUtil.decodeMetadata(buffer)
      if (track) {
        extra.push(track)
      }
    }
    const lines = parseCandyLyrics(text, extra, info.durationMs, chat, estimate)
    salmonLogger.addLog(TAG, `内嵌歌词，行数=${lines.length}`, false)
    const tag = chat ? TextEncodingUtil.decodeMetadata(info.artistData, info.artist) : ''
    const lrcArtist = chat ? /^\s*\[ar:\s*([^\]\r\n]+)\]/im.exec(text) : null
    return { lines, artist: tag.trim() || lrcArtist?.[1]?.trim() || '' }
  } catch (_) {
    if (!cancelled()) {
      salmonLogger.addLog(TAG, '内嵌歌词读取失败，保留原画面', true)
    }
    return undefined
  } finally {
    if (extractor !== undefined) {
      releaseThumbnailExtractor(extractor)
    }
  }
}
