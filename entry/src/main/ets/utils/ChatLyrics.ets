import { CandyLine, mergeCues } from './CandyLyrics'

export enum ChatSide {
  Left = 0,
  Right = 1,
  Both = 2,
  Credit = 3
}

export interface ChatMessage extends CandyLine {
  singer?: string
  partner?: string
  side: ChatSide
}

interface Voice {
  singer?: string
  text: string
  side: ChatSide
  skip: number
  marked: boolean
}

// Keep the credit classification in sync with vlc-harmony LyricTimeline.
// 单独出现“许可”“翻唱”也可能是歌词，要求有明确的版权或禁止使用措辞。
function isCopyrightNotice(text: string): boolean {
  const value = text.replace(/\s+/g, '')
  return /版权所有|版权声明|侵权必究|保留所有权利|allrightsreserved/i.test(value) ||
    /(?:不得|禁止|严禁|请勿|不允许|不可|谢绝).{0,24}(?:翻唱|翻录|转载|商用|商业使用|二次创作|改编|传播|复制|发行)/.test(
      value) ||
    /未经.{0,48}(?:许可|允许|授权|同意).{0,24}(?:禁止|不得|严禁|请勿|不可)/.test(value)
}

// 仅检查冒号前的职务，署名正文（含多人名单）原样保留。
function isCredit(text: string): boolean {
  const match = text.match(/^([^:：\n]{1,64})[:：]/)
  if (!match) {
    return false
  }
  const label = match[1].trim()
  // 版权署名可能合写为 OP/SP。仅匹配完整字段，避免误伤缩写艺名。
  const publishing = label.replace(/[\s.．]/g, '')
  if (/^(?:[os]p|originalpublisher|sub-?publisher|publisher)(?:[/／&＆+＋、][os]p)*$/i.test(publishing)) {
    return true
  }
  if (/^[a-z][a-z &/.'-]*\s+by$/i.test(label)) {
    return true
  }
  // 联合署名按岗位拆分，避免把“电吉他/键盘”当成两位合唱者。
  return label.split(/[/／&＆+＋、]/).every((part: string) => {
    const job = part.replace(/[\s()（）]/g, '')
    // “作曲Composer”和“Recording Engineer 录音工程师”按中文职务判断，保留原始署名。
    const bilingual = job.match(/^([\u3400-\u9fff]+)[a-z][a-z.'-]*$|^[a-z][a-z.'-]*([\u3400-\u9fff]+)$/i)
    return isCreditJob(bilingual ? bilingual[1] || bilingual[2] : job)
  })
}

function isCreditJob(job: string): boolean {
  // 仅匹配完整岗位名，避免把“小鼓手”等艺名也当作署名。
  if (/^(?:(?:爱尔兰|苏格兰)?风笛|鼓手|乐器技师|(?:现场|舞台|音响|乐器|钢琴)?调音(?:师|助理)?)$/.test(job) ||
    /^(?:uilleannpipes?|(?:irish|scottish)?bagpipes?|drummer|instrument(?:technician|tech)|tuning|tuner)$/i.test(job)) {
    return true
  }
  // 人声岗位后的姓名属于署名，保留“男声/女声”作为对唱提示。
  if (/^(?:(?:主|副|背景|伴奏|附加)?人声|主唱|领唱|(?:lead|backing|background|additional)?vocals?)$/i.test(job)) {
    return true
  }
  if (/(?:独奏|合奏|伴奏|重奏|制谱|记谱|打谱|配器|指挥|乐团首席)$/.test(job) ||
    /^(?:管弦乐|交响乐|弦乐|管乐)(?:团|队|首席)?$/.test(job)) {
    return true
  }
  return /(?:公司|工作室|厂牌|统筹|策划|宣发|宣传|推广|营销|运营|监制|出品人?|发行|制作(?:人|团队)?|版权|企划|总监|顾问|工程师)$/.test(
    job) ||
    /^(?:(?:专辑|单曲|歌曲|唱片)?封面(?:绘制|插画|摄影|美术)?|插画|美术|摄影|artwork|coverart(?:work)?)$/i.test(job) ||
    /(?:录音|混音|混录|母带|配唱)(?:师|棚|室|助理|指导|工程)?$/.test(job) ||
    /(?:编辑|修音|设计|经纪人?|协力|编写|编配|编程|演奏|编制|指导|助理)$/.test(job) ||
    /^(?:词|曲|作词|作曲|词曲|编曲|填词|谱曲|演唱|歌手|原唱|和声|合声|和音|伴唱|翻译|歌词)$/.test(job) ||
    /^(?:(?:木|电|民谣|古典|原声|节奏|主音)?吉他|贝斯|贝司|钢琴|键盘|架子鼓|鼓|打击乐器?|弦乐|管乐|乐团|[大中小]提琴|二胡|古筝|笛子|萨克斯)$/.test(
      job) ||
    /^(?:lyrics?|lyricist|music|composer|producer|arranger|artist|mixing|mastering|production|label)$/i.test(job) ||
    /^(?:percussion|drums?|bass|guitars?|guitarist|keyboards?|piano|strings|(?:violin|viola|cello)(?:solo)?|orchestra|conductor|(?:mixing|recording|mastering)(?:studio|engineer))$/i.test(
      job)
}

// 仅兜底识别两条明确署名中间的短字段，不吞掉单独的人名行或明确的 A/B 标记。
function betweenCredits(text: string): boolean {
  const field = text.match(/^([\u3400-\u9fff]{2,10})\s*[:：]\s*(\S.{0,47})$/)
  return !!field && !/^(?:[男女]声|合唱|齐唱|全体合唱|全体|全员|副歌|男女合唱|合唱部分)$/.test(field[1]) &&
    !/[，。！？]/.test(field[2])
}

// 连续未知字段仅在前后均有明确署名、每行都像外文人名或团名时补全。
function creditRows(fields: string[]): boolean[] {
  const credits = fields.map((field: string) => isCredit(field))
  let previous = -1
  for (let i = 0; i < fields.length; i++) {
    if (!credits[i]) {
      continue
    }
    if (previous >= 0 && i > previous + 1) {
      const gap = fields.slice(previous + 1, i)
      if (gap.every((field: string) => betweenCredits(field) && (gap.length === 1 ||
        /[:：]\s*[A-Z][a-zA-Z.'-]*(?:\s+[A-Z][a-zA-Z.'-]*)+$/.test(field)))) {
        credits.fill(true, previous + 1, i)
      }
    }
    previous = i
  }
  return credits
}

// Interpret only lyric labels. Keep credits, time-of-day and ordinary dialogue intact.
function voice(text: string, names: Map<string, ChatSide>): Voice {
  const plain: Voice = {
    text,
    side: ChatSide.Left,
    skip: 0,
    marked: false
  }
  const enclosed = /^[（(]([^()（）]+)[）)]$/.exec(text)
  if (enclosed && !/^(?:男声?|女声?|副歌|chorus)$/i.test(enclosed[1])) {
    return {
      text: enclosed[1],
      side: ChatSide.Both,
      skip: 1,
      marked: true
    }
  }
  const tag = /^[【\[（(]([^】\]）)]{1,24})[】\]）)]\s*[:：]?\s*/.exec(text) ??
    /^([^:：]{1,24})[:：]\s*/.exec(text)
  if (!tag) {
    return plain
  }
  const name = tag[1].trim().toLowerCase()
  if (/\d$/.test(name) && /^\d/.test(text.slice(tag[0].length)) && !/^v[12]$/.test(name)) {
    return plain
  }
  let singer = ''
  let side = ChatSide.Left
  if (/^(男声?|a|v1)$/.test(name)) {
    side = ChatSide.Left
  } else if (/^(女声?|b|v2)$/.test(name)) {
    side = ChatSide.Right
  } else if (/^(合|合唱|合唱部分|全体|全员|齐唱|全体合唱|副歌|chorus|duet|group|all|a\+b|男女合唱)$/.test(name)) {
    side = ChatSide.Both
  } else {
    if (/^[【\[（(]/.test(text) ||
      /^(词|曲|作词|作曲|编曲|制作人|演唱|歌手|和声|翻译|混音|我说|你说|他说|她说|旁白|注|备注|https?|ftp|verse|intro|bridge|lyrics|music|producer)$/i.test(
        name)) {
      return plain
    }
    const people = name.split(/\s*[+＋&＆、/／]\s*/)
    if (!people.every((part: string): boolean =>
    /^[\u3400-\u9fff\u3040-\u30ff\uac00-\ud7af][\u3400-\u9fff\u3040-\u30ff\uac00-\ud7af·A-Za-z0-9]{0,9}$|^[a-zÀ-ÿ][a-zÀ-ÿ.' -]{0,22}$/i.test(
      part))) {
      return plain
    }
    singer = tag[1].trim()
    if (people.length > 1) {
      side = ChatSide.Both
    } else {
      side = names.get(name) ?? (names.size % 2 === 0 ? ChatSide.Left : ChatSide.Right)
      names.set(name, side)
    }
  }
  return {
    text: text.slice(tag[0].length),
    singer,
    side,
    skip: Array.from(tag[0]).length,
    marked: true
  }
}

// A closed parenthesis range affects just those rows, never the singer after it.
function chorusRanges(text: string[], credits: boolean[]): Set<number> {
  const ranges = new Set<number>()
  let first = -1
  for (let i = 0; i < text.length; i++) {
    const value = text[i]
    if (!value || credits[i]) {
      first = -1
    } else if (/^[（(][^()（）]+$/.test(value)) {
      first = i
    } else if (first >= 0 && /^[^()（）]+[）)]$/.test(value)) {
      const notice = isCopyrightNotice(text.slice(first, i + 1).join(''))
      for (let j = first; j <= i; j++) {
        if (notice) {
          credits[j] = true
        } else {
          ranges.add(j)
        }
      }
      first = -1
    } else if (/[()（）]/.test(value)) {
      first = -1
    }
    if (isCopyrightNotice(value)) {
      credits[i] = true
    }
  }
  return ranges
}

function reading(lead: ChatMessage, line: CandyLine, text: string): boolean {
  if (lead.side === ChatSide.Credit || line.start - lead.start > 80 ||
    !/[\u3041-\u30ff]/.test(lead.chars.join('')) || /[\u3041-\u30ff]/.test(text) ||
    line.times.some((t: number): boolean => t > 0)) {
    return false
  }
  const chinese = /[\u3400-\u9fff]/.test(text)
  if (!chinese && !/^[（(]?\s*[a-zāīūēō]+(?:[\s'-]+[a-zāīūēō]+)+\s*[）)]?$/i.test(text)) {
    return false
  }
  if (!lead.translation || (chinese && !/[\u3400-\u9fff]/.test(lead.translation))) {
    lead.translation = text
  }
  return true
}

// Classify before bilingual merging: two simultaneous singers are not translations.
export function chatMessages(lines: CandyLine[], artist: string = ''): ChatMessage[] {
  const sorted = lines.slice().sort((a: CandyLine, b: CandyLine): number => a.start - b.start)
  const text = sorted.map((line: CandyLine): string => line.chars.join('').trim())
  const credits = creditRows(text)
  const ranges = chorusRanges(text, credits)
  const names = new Map<string, ChatSide>()
  const result: ChatMessage[] = []
  let current: ChatSide | undefined = undefined
  const voices = new Set<ChatSide>()
  const singers = new Map<ChatSide, string>()
  const credited = text.find((row: string): boolean => /^(演唱|歌手|主唱|artist)\s*[:：]/i.test(row))
  const artists = (artist || credited?.replace(/^[^:：]+[:：]/, '') || '').trim()
    .split(/\s*(?:[、&＆+＋;；,，/／]|\bfeat\.?\s+)\s*/i).filter((value: string): boolean => !!value)
  let explicitGroup = false
  for (let i = 0; i < sorted.length; ) {
    const start = sorted[i].start
    const speakers = new Map<ChatSide, CandyLine[]>()
    const unmarked: CandyLine[] = []
    while (i < sorted.length && sorted[i].start === start) {
      const j = i++
      const line = sorted[j]
      const raw = text[j]
      if (line.section) {
        const section = voice('[' + line.section + ']', names)
        current = section.marked ? section.side : undefined
        if (current !== undefined && current !== ChatSide.Both) {
          voices.add(current)
        }
        if (current === ChatSide.Both && !/^(副歌|chorus)$/i.test(line.section)) {
          explicitGroup = true
        }
      }
      if (!raw) {
        continue
      }
      if (/^\[(主歌|verse)\]$/i.test(raw)) {
        current = undefined
        continue
      }
      if (credits[j]) {
        current = undefined
        result.push({
          start,
          chars: line.chars,
          times: line.times,
          side: ChatSide.Credit
        })
        continue
      }
      const label = voice(raw, names)
      let side: ChatSide | undefined = undefined
      if (label.marked) {
        side = label.side
        if (side !== ChatSide.Both) {
          voices.add(side)
          if (label.singer) {
            singers.set(side, label.singer)
          }
        } else if (label.singer) {
          const pair = label.singer.split(/\s*[+＋&＆、/／]\s*/)
          if (!singers.has(ChatSide.Left)) {
            singers.set(ChatSide.Left, pair[0])
          }
          if (!singers.has(ChatSide.Right)) {
            singers.set(ChatSide.Right, pair[1])
          }
          explicitGroup = true
        } else if (/^[【\[（(]?(合唱部分|合唱|合|男女合唱|全体合唱|全体|全员|齐唱|duet|group|all|a\+b)[】\]）):：]/i.test(
          raw)) {
          explicitGroup = true
        }
        const localTag = /^\[(?:A|B|v1|v2|合|合唱|副歌|chorus|group|all|duet|A\+B)\]/i.test(raw)
        const enclosed = /^[（(].+[）)]$/.test(raw)
        if (!label.text || (!localTag && !enclosed)) {
          current = side
        }
      }
      if (!label.text) {
        continue
      }
      let body = label.text
      let skip = label.skip
      if (ranges.has(j) || /^[（(][^()（）]+[）)]$/.test(body)) {
        side = ChatSide.Both
        body = body.replace(/^[（(]\s*/, '').replace(/\s*[）)]$/, '')
        skip += label.text.indexOf(body)
      }
      if (!body) {
        continue
      }
      const chars = Array.from(body)
      const row: CandyLine = {
        start,
        chars,
        times: line.times.slice(skip, skip + chars.length),
        translation: line.translation,
        estimateSpan: line.estimateSpan
      }
      if (side === undefined) {
        unmarked.push(row)
      } else {
        const bucket = speakers.get(side) ?? new Array<CandyLine>()
        bucket.push(row)
        speakers.set(side, bucket)
      }
    }
    if (!speakers.size) {
      const previous = result[result.length - 1]
      const remaining = unmarked.filter((row: CandyLine): boolean =>
      !previous || !reading(previous, row, row.chars.join('')))
      if (!remaining.length) {
        continue
      }
      speakers.set(current ?? ChatSide.Left, remaining)
    } else if (unmarked.length) {
      // Unlabelled translations follow the leading voice; never discard a second marked voice.
      for (const bucket of speakers.values()) {
        for (const row of unmarked) {
          bucket.push(row)
        }
        break
      }
    }
    for (const entry of speakers.entries()) {
      const lead = mergeCues(entry[1])[0]
      if (!lead || !lead.chars.length) {
        continue
      }
      const side = entry[0]
      result.push({
        start,
        chars: lead.chars,
        times: lead.times,
        translation: lead.translation,
        estimateSpan: lead.estimateSpan,
        side,
        singer: singers.get(side === ChatSide.Both ? ChatSide.Left : side),
        partner: side === ChatSide.Both ? singers.get(ChatSide.Right) : undefined
      })
    }
  }
  // Decide after the whole track is known. A lone B/female part is still a solo.
  const solo = voices.size < 2 && !explicitGroup && artists.length < 2
  const left = singers.get(ChatSide.Left) || artists[0]
  const right = singers.get(ChatSide.Right) || artists[1]
  for (const message of result) {
    if (message.side === ChatSide.Credit) {
      continue
    }
    if (solo) {
      message.side = ChatSide.Left
      message.singer = message.singer || left || right
      message.partner = undefined
    } else {
      message.singer = message.singer || (message.side === ChatSide.Right ? right : left)
      if (message.side === ChatSide.Both) {
        message.partner = message.partner || right
      }
    }
  }
  return result
}
