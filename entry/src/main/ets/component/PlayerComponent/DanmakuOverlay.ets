import { displaySync } from '@kit.ArkGraphics2D'
import { LengthMetricsUnit } from '@kit.ArkUI'
import { systemDateTime } from '@kit.BasicServicesKit'
import {
  DanmakuClock,
  DanmakuScheduler,
  DanmakuSprite,
  DanmakuTextCache,
  DanmakuTextMetrics
} from '../../utils/DanmakuCore'
import { DanmakuSession } from '../../utils/DanmakuSession'
import { loadLyricCover, LyricCover } from '../../utils/CandyCover'
import { loadCandyLyrics } from '../../utils/CandySource'
import { ChatScene } from '../../utils/ChatScene'
import { Scenery } from '../../utils/LyricScenery'
import { DEFAULT_CANDY } from '../../utils/CandyPalette'
import { ScenicScene } from '../../utils/ScenicScene'
import { CandyScene } from '../../utils/CandyScene'
import { DanmakuGL } from '../../utils/DanmakuGL'
import { salmonLogger } from 'salmonlogger'
import ToolsUtil from '../../utils/ToolsUtil'

/** Shared timeline with a dedicated transparent GL surface. */
@ComponentV2
export struct DanmakuOverlay {
  @Param songTitle: string = ''
  @Param lyricUri: string = ''
  @Param lyricTheme: number = 0
  @Param estimateLrcWords: boolean = false
  @Local lyricScene: CandyScene | ChatScene | ScenicScene | undefined = undefined
  private lyricGeneration: number = 0
  @Param session: DanmakuSession = new DanmakuSession()
  @Param mediaKey: string = ''
  @Param playbackTime: number = 0
  @Param playing: boolean = false
  @Param buffering: boolean = false
  @Param seeking: boolean = false
  @Param speed: number = 1
  @Param visible: boolean = true
  @Local renderFailed: boolean = false
  private gl: DanmakuGL = new DanmakuGL()
  private surface: XComponentController = new XComponentController()
  private measureContext: OffscreenCanvasRenderingContext2D =
    new OffscreenCanvasRenderingContext2D(1, 1, new RenderingContextSettings(true), LengthMetricsUnit.PX)
  private viewWidth: number = 0
  private viewHeight: number = 0
  private startupTimer: number = -1
  private preparationTimer: number = -1
  private mounted: boolean = false
  private wasSeeking: boolean = false
  private sync: displaySync.DisplaySync | undefined = undefined
  private clock: DanmakuClock = new DanmakuClock()
  private scheduler: DanmakuScheduler = new DanmakuScheduler()
  private measurements: DanmakuTextCache = new DanmakuTextCache()
  private preparationTime: number = 0
  private preparationFont: number = 0
  private preparationOffset: number = 0
  private ready: boolean = false
  private started: boolean = false

  aboutToAppear(): void {
    this.mounted = true
    this.loadLyrics()
    this.scheduler.load(this.session.items)
    this.clock.sample(this.playbackTime, this.now(), true)
    this.sync = displaySync.create()
    this.sync.setExpectedFrameRateRange({ min: 30, max: 60, expected: 60 })
    this.sync.on('frame', (info: displaySync.IntervalInfo): void => {
      const now = this.now()
      const target = info.targetTimestamp / 1000000
      // Use the presentation cadence, rather than JS callback arrival jitter.
      this.draw(Number.isFinite(target) && target >= now && target - now <= 100 ? target : now)
    })
  }

  aboutToDisappear(): void {
    this.mounted = false
    this.lyricGeneration++
    this.releaseGL()
    this.ready = false
    this.sync?.stop()
    this.sync?.off('frame')
    this.sync = undefined
    this.started = false
    this.measurements.clear()
  }

  @Monitor('songTitle', 'lyricUri', 'lyricTheme', 'estimateLrcWords')
  async loadLyrics(): Promise<void> {
    const generation = ++this.lyricGeneration
    if (this.lyricScene) {
      this.lyricScene = undefined
      try {
        this.gl.releaseScene()
      } catch (_) {
        this.failGL('释放歌词纹理失败')
        return
      }
      this.refresh()
    }
    if (!this.lyricUri) return
    salmonLogger.addLog('CandyLyrics', '纯音频歌词开关已启用，开始匹配', false)
    const source = await loadCandyLyrics(this.lyricUri,
      (): boolean => !this.mounted || generation !== this.lyricGeneration, this.lyricTheme === 2, this.estimateLrcWords)
    if (!this.mounted || generation !== this.lyricGeneration || !source || !source.lines.length) return
    const lines = source.lines
    const cover: LyricCover = this.lyricTheme === Scenery.Stars || this.lyricTheme === Scenery.Ink ?
      { palette: DEFAULT_CANDY } : await loadLyricCover(this.mediaKey)
    if (!this.mounted || generation !== this.lyricGeneration) return
    if (this.lyricTheme >= Scenery.Stars) {
      this.lyricScene = new ScenicScene(lines, this.lyricTheme, cover.palette, this.songTitle)
    } else if (this.lyricTheme === 2) {
      this.lyricScene = new ChatScene(lines, cover, source.artist)
    } else {
      this.lyricScene = new CandyScene(lines, cover.palette)
    }
    salmonLogger.addLog('CandyLyrics', `歌词就绪，GL已初始化=${this.ready}，页面可见=${this.visible}`, false)
    this.refresh()
  }

  @Monitor('mediaKey')
  mediaChanged(): void {
    this.scheduler.reset()
    this.gl.cancelPreparation()
    this.clock.sample(this.playbackTime, this.now(), true)
    this.refresh()
  }

  @Monitor('session.items')
  sourceChanged(): void {
    this.scheduler.load(this.session.items)
    this.measurements.clear()
    if (!this.renderFailed && this.ready) {
      try {
        this.gl.clear()
      } catch (_) {
        this.failGL('清理文字纹理失败')
      }
    }
    this.refresh()
  }

  @Monitor('playbackTime')
  positionChanged(): void {
    this.clock.sample(this.playbackTime, this.now())
    if (!this.started) {
      this.draw()
    }
  }

  @Monitor('playing', 'buffering', 'seeking', 'speed', 'visible', 'session.enabled',
    'session.fontSize', 'session.opacity', 'session.area', 'session.offsetMs')
  stateChanged(): void {
    this.refresh()
  }

  build() {
    Stack() {
      if (!this.renderFailed && (this.lyricScene || (this.session.enabled && this.session.items.length > 0))) {
        XComponent({ type: XComponentType.SURFACE, controller: this.surface })
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Transparent)
          .hitTestBehavior(HitTestMode.None)
          .onLoad(() => {
            this.openGL()
          })
          .onDestroy(() => {
            this.ready = false
            this.sync?.stop()
            this.started = false
            this.releaseGL()
          })
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.None)
    .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
      const width = Math.round(Number(size.width))
      const height = Math.round(Number(size.height))
      if (width === this.viewWidth && height === this.viewHeight) {
        return
      }
      this.viewWidth = width
      this.viewHeight = height
      this.scheduler.reset()
      this.gl.cancelPreparation()
      this.draw()
    })
  }

  private measure: (text: string, font: number) => DanmakuTextMetrics =
    (text: string, font: number): DanmakuTextMetrics => this.measureText(text, font)

  private cachedMeasure: (text: string, font: number) => DanmakuTextMetrics | undefined =
    (text: string, font: number): DanmakuTextMetrics | undefined => this.measurements.get(`${font}:${text}`)

  private preparationNow: () => number = (): number => this.now()

  private now(): number {
    return systemDateTime.getUptime(systemDateTime.TimeType.STARTUP)
  }

  private refresh(): void {
    const seekChanged = this.seeking !== this.wasSeeking
    if (seekChanged) {
      this.wasSeeking = this.seeking
      this.scheduler.reset()
      this.gl.cancelPreparation()
    }
    const running = this.visible && (this.lyricScene !== undefined ||
      (this.session.enabled && this.session.items.length > 0)) &&
      this.playing && !this.buffering && !this.seeking
    this.clock.setState(running, this.speed, this.now())
    // Re-anchor on lifecycle/state changes, not the seek preview position.
    this.clock.sample(this.playbackTime, this.now(), seekChanged)
    if (this.ready && running && !this.started) {
      this.sync?.start()
      this.started = true
    } else if (!running && this.started) {
      this.sync?.stop()
      this.started = false
    }
    this.draw()
  }

  private draw(stamp: number = this.now()): void {
    if (!this.ready) {
      return
    }
    const width = Math.round(this.viewWidth)
    const height = Math.round(this.viewHeight)
    if (width <= 0 || height <= 0) {
      return
    }
    if (!this.visible || this.seeking) {
      if (!this.lyricScene) this.drawGL([], width, height)
      return
    }
    const now = this.clock.at(stamp)
    let scene: Float32Array | undefined = undefined
    if (this.lyricScene) {
      try {
        scene = this.lyricScene.frame(this.gl, width, height, now)
      } catch (_) {
        salmonLogger.addLog('CandyScene', '歌词绘制失败，保留弹幕', true)
        this.lyricScene = undefined
        try {
          this.gl.releaseScene()
        } catch (_) {
          this.failGL('释放歌词纹理失败')
          return
        }
        this.refresh()
        return
      }
    }
    if (!this.session.enabled || !this.session.items.length) {
      this.drawGL([], width, height, scene)
      return
    }
    if (this.preparationFont !== this.session.fontSize || this.preparationOffset !== this.session.offsetMs) {
      this.preparationFont = this.session.fontSize
      this.preparationOffset = this.session.offsetMs
      this.scheduler.reset()
      this.gl.cancelPreparation()
    }
    this.preparationTime = now - this.session.offsetMs
    const sprites = this.scheduler.frame(this.preparationTime,
      width, height, this.session.fontSize, this.session.area, this.cachedMeasure)
    this.drawGL(sprites, width, height, scene)
  }

  private measureText(text: string, font: number): DanmakuTextMetrics {
    const key = `${font}:${text}`
    const cached = this.measurements.get(key)
    if (cached) {
      return cached
    }
    this.measureContext.font = `${font}px sans-serif`
    this.measureContext.textBaseline = 'alphabetic'
    const bounds = this.measureContext.measureText(text)
    const hasBounds = Number.isFinite(bounds.actualBoundingBoxAscent) &&
      Number.isFinite(bounds.actualBoundingBoxDescent) &&
      bounds.actualBoundingBoxAscent + bounds.actualBoundingBoxDescent > 0
    const measured: DanmakuTextMetrics = {
      width: bounds.width,
      ascent: hasBounds ? Math.max(0, bounds.actualBoundingBoxAscent) : font,
      descent: hasBounds ? Math.max(0, bounds.actualBoundingBoxDescent) : font * 0.3
    }
    this.measurements.set(key, measured)
    return measured
  }

  private drawGL(sprites: DanmakuSprite[], width: number, height: number, scene?: Float32Array): void {
    try {
      if (!this.gl.draw(sprites, width, height, this.session.opacity, this.preparationTime, scene)) {
        this.failGL(`提交弹幕帧失败，状态：${this.gl.status()}`)
      } else {
        this.schedulePreparation()
      }
    } catch (_) {
      this.failGL('绘制弹幕失败')
    }
  }

  private preparationAhead(): number {
    return this.started ? Math.max(0, Math.min(2000, this.speed * 500)) : 0
  }

  private schedulePreparation(): void {
    if (this.preparationTimer >= 0 || !this.mounted || !this.ready || !this.visible ||
      !this.session.enabled || this.seeking ||
      (!this.gl.hasPendingTextures() &&
        !this.scheduler.hasPendingPreparation(this.preparationTime, this.preparationAhead()))) {
      return
    }
    this.preparationTimer = setTimeout(() => {
      this.preparationTimer = -1
      if (!this.mounted || !this.ready || !this.visible || !this.session.enabled || this.seeking) {
        return
      }
      try {
        const measured = this.scheduler.prepare(this.preparationTime, this.session.fontSize,
          this.preparationAhead(), this.measure, this.preparationNow)
        this.gl.prefetch(this.scheduler.upcoming())
        const prepared = this.gl.prepare()
        // During playback the next VSync presents it. Paused seeks drain a finite preparation queue.
        if (!this.started) {
          if (measured || prepared) {
            this.draw()
            this.schedulePreparation()
          }
        }
      } catch (_) {
        this.failGL('准备弹幕文字纹理失败')
      }
    }, this.started ? 0 : 16)
  }

  private releaseGL(): void {
    if (this.preparationTimer >= 0) {
      clearTimeout(this.preparationTimer)
      this.preparationTimer = -1
    }
    if (this.startupTimer >= 0) {
      clearTimeout(this.startupTimer)
      this.startupTimer = -1
    }
    try {
      this.lyricScene?.reset()
      this.gl.close()
    } catch (_) {
      salmonLogger.addLog('Danmaku', '释放弹幕渲染器失败', true)
    }
  }

  private failGL(reason: string): void {
    if (this.renderFailed || !this.mounted) {
      return
    }
    this.renderFailed = true
    this.ready = false
    this.sync?.stop()
    this.started = false
    this.releaseGL()
    salmonLogger.addLog('Danmaku', `弹幕渲染已停止：${reason}`, true)
    if (!this.session.enabled || !this.session.items.length) return
    ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.danmaku_render_failed').id))
  }

  private openGL(): void {
    if (!this.mounted || this.renderFailed) {
      return
    }
    try {
      const surfaceId = this.surface.getXComponentSurfaceId()
      const onStatus = (status: number): void => {
        if (!this.mounted || this.renderFailed) {
          return
        }
        try {
          if (status < 0) {
            this.failGL('弹幕渲染器异常')
          } else if (status === 1 && !this.ready) {
            this.ready = true
            if (this.lyricScene) salmonLogger.addLog('CandyLyrics', '歌词 GL 初始化完成', false)
            clearTimeout(this.startupTimer)
            this.startupTimer = -1
            this.refresh()
          }
        } catch (_) {
          this.failGL('处理弹幕状态失败')
        }
      }
      if (!surfaceId || !this.gl.open(surfaceId, this.getUIContext().vp2px(1), onStatus)) {
        this.failGL('创建弹幕渲染器失败')
        return
      }
      // One watchdog for a stuck initialization; readiness/failure comes from native events.
      this.startupTimer = setTimeout(() => {
        this.startupTimer = -1
        if (this.mounted && !this.renderFailed && !this.ready) {
          this.failGL('弹幕渲染器初始化超时')
        }
      }, 3000)
    } catch (_) {
      this.failGL('初始化弹幕渲染器异常')
    }
  }
}
