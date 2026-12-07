export enum PlayerControlId {
  PICTURE_IN_PICTURE = 'picture_in_picture',
  DANMAKU = 'danmaku',
  SUBTITLES = 'subtitles',
  VIDEO_TRACK = 'video_track',
  AUDIO_TRACK = 'audio_track',
  CHAPTERS = 'chapters',
  ASPECT = 'aspect',
  ROTATION_LOCK = 'rotation_lock',
  PREVIOUS = 'previous',
  PLAY_PAUSE = 'play_pause',
  NEXT = 'next',
  CAST = 'cast',
  SETTINGS = 'settings',
  SPEED = 'speed',
  PLAYLIST = 'playlist',
  ROTATE = 'rotate',
  SCREENSHOT = 'screenshot',
  LOCK_SCREEN = 'lock_screen'
}

export enum PlayerControlsSide {
  AUTO = 'auto',
  LEFT = 'left',
  RIGHT = 'right'
}

export interface PlayerControlsProfile {
  top: PlayerControlId[]
  bottom: PlayerControlId[]
  overflow: PlayerControlId[]
  side: PlayerControlsSide
  showScreenshot: boolean
  showLock: boolean
}

export interface PlayerControlsLayoutConfig {
  version: number
  portrait?: PlayerControlsProfile
  landscape?: PlayerControlsProfile
}

export interface PlayerControlsBarLayout {
  visible: PlayerControlId[]
  overflow: PlayerControlId[]
}

export interface PlayerControlsTopBarLayout extends PlayerControlsBarLayout {
  pictureInPictureBeforeTitle: boolean
}

export interface PlayerControlsCapabilities {
  videoTrack: boolean
  chapters: boolean
  aspect: boolean
}

export interface ResolvedPlayerControlsLayout {
  top: PlayerControlsTopBarLayout
  bottom: PlayerControlsBarLayout
}

export const PLAYER_CONTROLS_LAYOUT_VERSION: number = 1

const TOP_CONTROLS: PlayerControlId[] = [
  PlayerControlId.PICTURE_IN_PICTURE, PlayerControlId.DANMAKU, PlayerControlId.SUBTITLES, PlayerControlId.VIDEO_TRACK,
  PlayerControlId.AUDIO_TRACK, PlayerControlId.CHAPTERS, PlayerControlId.ASPECT, PlayerControlId.ROTATION_LOCK
]
const BOTTOM_CONTROLS: PlayerControlId[] = [
  PlayerControlId.PREVIOUS, PlayerControlId.PLAY_PAUSE, PlayerControlId.NEXT, PlayerControlId.CAST,
  PlayerControlId.SETTINGS, PlayerControlId.SPEED, PlayerControlId.PLAYLIST, PlayerControlId.ROTATE
]
const CONTROL_WIDTH = 40
const TOP_CONTROL_GAP = 8
const TOP_TITLE_WIDTH = 52
const TOP_HORIZONTAL_PADDING = 56
const LANDSCAPE_EXTRA_PADDING = 15

export function getDefaultPlayerControlsProfile(): PlayerControlsProfile {
  return {
    top: [...TOP_CONTROLS],
    bottom: [...BOTTOM_CONTROLS],
    overflow: [],
    side: PlayerControlsSide.AUTO,
    showScreenshot: true,
    showLock: true
  }
}

export function isDefaultPlayerControlsProfile(profile: PlayerControlsProfile): boolean {
  return profile.side === PlayerControlsSide.AUTO && profile.showScreenshot && profile.showLock &&
    profile.overflow.length === 0 &&
    profile.top.length === TOP_CONTROLS.length && profile.top.every((id, index) => id === TOP_CONTROLS[index]) &&
    profile.bottom.length === BOTTOM_CONTROLS.length && profile.bottom.every((id, index) => id === BOTTOM_CONTROLS[index])
}

export function copyPlayerControlsProfile(profile: PlayerControlsProfile): PlayerControlsProfile {
  return {
    top: [...profile.top],
    bottom: [...profile.bottom],
    overflow: [...profile.overflow],
    side: profile.side,
    showScreenshot: profile.showScreenshot,
    showLock: profile.showLock
  }
}

function allowedOrder(input: PlayerControlId[] | undefined, defaults: PlayerControlId[]): PlayerControlId[] {
  const order = new Set<PlayerControlId>()
  if (Array.isArray(input)) {
    for (const id of input) {
      if (defaults.includes(id)) {
        order.add(id)
      }
    }
  }
  defaults.forEach(id => order.add(id))
  return Array.from(order)
}

function normalizeProfile(value?: PlayerControlsProfile): PlayerControlsProfile | undefined {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    return undefined
  }
  const top = allowedOrder(value.top, TOP_CONTROLS)
  const bottom = allowedOrder(value.bottom, BOTTOM_CONTROLS)
  const overflow = Array.isArray(value.overflow) ? value.overflow.filter(id =>
    id !== PlayerControlId.PLAY_PAUSE && (top.includes(id) || bottom.includes(id))) : []
  const side = value.side === PlayerControlsSide.LEFT || value.side === PlayerControlsSide.RIGHT ?
    value.side : PlayerControlsSide.AUTO
  return {
    top: top,
    bottom: bottom,
    overflow: Array.from(new Set(overflow)),
    side: side,
    showScreenshot: value.showScreenshot !== false,
    showLock: value.showLock !== false
  }
}

export function normalizePlayerControlsLayout(value?: PlayerControlsLayoutConfig): PlayerControlsLayoutConfig {
  if (!value || value.version !== PLAYER_CONTROLS_LAYOUT_VERSION) {
    return { version: PLAYER_CONTROLS_LAYOUT_VERSION }
  }
  return {
    version: PLAYER_CONTROLS_LAYOUT_VERSION,
    portrait: normalizeProfile(value.portrait),
    landscape: normalizeProfile(value.landscape)
  }
}

export function decodePlayerControlsLayout(value: string): PlayerControlsLayoutConfig {
  if (value) {
    try {
      return normalizePlayerControlsLayout(JSON.parse(value) as PlayerControlsLayoutConfig)
    } catch (_) {
      // Corrupt settings fall back to the built-in layout.
    }
  }
  return { version: PLAYER_CONTROLS_LAYOUT_VERSION }
}

function isAvailable(id: PlayerControlId, capabilities: PlayerControlsCapabilities): boolean {
  switch (id) {
    case PlayerControlId.VIDEO_TRACK:
      return capabilities.videoTrack
    case PlayerControlId.CHAPTERS:
      return capabilities.chapters
    case PlayerControlId.ASPECT:
      return capabilities.aspect
    default:
      return true
  }
}

function controlWidth(id: PlayerControlId): number {
  return id === PlayerControlId.ASPECT ? 80 : CONTROL_WIDTH
}

function resolveBar(ids: PlayerControlId[], requestedOverflow: Set<PlayerControlId>, width: number,
  gap: number): PlayerControlsBarLayout {
  const pinned = ids.filter(id => !requestedOverflow.has(id) || id === PlayerControlId.PLAY_PAUSE)
  const pinnedWidth = pinned.reduce((total, id) => total + controlWidth(id) + gap, 0)
  if (pinned.length === ids.length && pinnedWidth <= width) {
    return { visible: pinned, overflow: [] }
  }

  // Reserve room for the overflow trigger and keep play/pause pinned wherever it is ordered.
  const fixedWidth = pinned.includes(PlayerControlId.PLAY_PAUSE) ? CONTROL_WIDTH + gap : 0
  let remaining = width - CONTROL_WIDTH - gap - fixedWidth
  const visible: PlayerControlId[] = []
  const overflow: PlayerControlId[] = []
  for (const id of ids) {
    const cost = controlWidth(id) + gap
    if (id === PlayerControlId.PLAY_PAUSE) {
      visible.push(id)
    } else if (!requestedOverflow.has(id) && cost <= remaining) {
      visible.push(id)
      remaining -= cost
    } else {
      overflow.push(id)
    }
  }
  return { visible: visible, overflow: overflow }
}

export function resolvePlayerControlsLayout(profile: PlayerControlsProfile, screenWidth: number, screenHeight: number,
  capabilities: PlayerControlsCapabilities): ResolvedPlayerControlsLayout {
  const width = Number.isFinite(screenWidth) ? Math.max(0, screenWidth) : 0
  const portrait = screenHeight > width
  // The top row reserves its existing outer padding, back button and a minimum space for the title.
  const fixedTopWidth = TOP_HORIZONTAL_PADDING + CONTROL_WIDTH + TOP_TITLE_WIDTH + TOP_CONTROL_GAP * 2 +
    (portrait ? 0 : LANDSCAPE_EXTRA_PADDING)
  const requestedOverflow = new Set(profile.overflow)
  const top = resolveBar(profile.top.filter(id => isAvailable(id, capabilities)), requestedOverflow,
    width - fixedTopWidth, TOP_CONTROL_GAP)
  return {
    top: {
      visible: top.visible,
      overflow: top.overflow,
      pictureInPictureBeforeTitle: profile.top[0] === PlayerControlId.PICTURE_IN_PICTURE &&
        top.visible[0] === PlayerControlId.PICTURE_IN_PICTURE
    },
    bottom: resolveBar(profile.bottom.filter(id => isAvailable(id, capabilities)), requestedOverflow, width * 0.95, 4)
  }
}
