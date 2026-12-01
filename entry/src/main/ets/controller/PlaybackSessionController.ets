import { PlayerEngine } from '../common/NavigationCommon'
import { SubtitleMode } from '../common/enum/SubtitleMode'
import { SweetRepeatMode } from '../common/enum/SweetRepeatMode'
import { VideoMetadata } from '../interfaces/VideoMetadataInterface'
import { PlayerControllerFactory, PlayerControllerInterface } from './PlayerControllerFactory'
import { salmonLogger } from 'salmonlogger'
import { SleepTimerController } from './SleepTimerController'
import { AbLoopController } from './AbLoopController'
import { PlaybackPolicyController } from './PlaybackPolicyController'

const TAG = 'PlaybackSessionController'
const ENGINE_SWITCH_RELEASE_TIMEOUT = 1500

class PlaybackSessionSnapshot {
  nowPlaying: VideoMetadata | undefined = undefined
  videoMetaDataList: VideoMetadata[] = []
  playTime: number = 0
  playing: boolean = true
  skipHistory: boolean = false
  speed: number = 1
  repeatMode: SweetRepeatMode = SweetRepeatMode.LIST
  selectedText: string | undefined = undefined
  subtitleSelected: SubtitleMode = SubtitleMode.NONE
  screenWidth: number = 0
  screenHeight: number = 0
  angle: number = 0
  scaleFactor: number = 1
  translateX: number = 0
  translateY: number = 0
  showControl: boolean = false

  isLock: boolean = false
  rotationLocked: boolean = false
  volume: number = 0
  volumeActually: number = 0
  screenBrightness: number = 0
  subtitlePosition: number = 90
  subtitleSize: number = 22

  static capture(player: PlayerControllerInterface, resumePlayback?: boolean): PlaybackSessionSnapshot {
    const snapshot = new PlaybackSessionSnapshot()
    snapshot.nowPlaying = player.nowPlaying
    snapshot.videoMetaDataList = player.videoMetaDataList
    snapshot.playTime = player.playbackPositionMs
    snapshot.playing = resumePlayback ?? player.playing
    snapshot.skipHistory = player.skipHistory
    snapshot.speed = player.speed
    snapshot.repeatMode = player.repeatMode
    snapshot.selectedText = player.selectedText
    snapshot.subtitleSelected = player.subtitleSelected
    snapshot.screenWidth = player.screenWidth
    snapshot.screenHeight = player.screenHeight
    snapshot.angle = player.angle
    snapshot.scaleFactor = player.scaleFactor
    snapshot.translateX = player.translateX
    snapshot.translateY = player.translateY
    snapshot.showControl = player.showControl

    snapshot.isLock = player.isLock
    snapshot.rotationLocked = player.rotationLocked
    snapshot.volume = player.volume
    snapshot.volumeActually = player.volumeActually
    snapshot.screenBrightness = player.screenBrightness
    snapshot.subtitlePosition = player.subtitlePosition
    snapshot.subtitleSize = player.subtitleSize
    return snapshot
  }

  apply(player: PlayerControllerInterface): void {
    player.nowPlaying = this.nowPlaying
    player.videoMetaDataList = this.videoMetaDataList
    player.playTime = this.playTime
    player.initialPlayTime = this.playTime
    player.initialPlaying = this.playing
    player.skipHistory = this.skipHistory
    player.speed = this.speed
    player.repeatMode = this.repeatMode
    player.selectedText = this.selectedText
    player.subtitleSelected = this.subtitleSelected
    player.screenWidth = this.screenWidth
    player.screenHeight = this.screenHeight
    player.angle = this.angle
    player.scaleFactor = this.scaleFactor
    player.translateX = this.translateX
    player.translateY = this.translateY
    player.showControl = this.showControl

    player.isLock = this.isLock
    player.rotationLocked = this.rotationLocked
    player.volume = this.volume
    player.volumeActually = this.volumeActually
    player.screenBrightness = this.screenBrightness
    player.subtitlePosition = this.subtitlePosition
    player.subtitleSize = this.subtitleSize
  }
}

@ObservedV2
export class PlaybackSessionController {
  readonly policy: PlaybackPolicyController = new PlaybackPolicyController()

  get sleepTimer(): SleepTimerController { return this.policy.sleepTimer }
  get abLoop(): AbLoopController { return this.policy.abLoop }
  get onAbLoopFailed(): () => void { return this.policy.onAbLoopFailed }
  set onAbLoopFailed(callback: () => void) { this.policy.onAbLoopFailed = callback }

  private switchTask: Promise<PlayerControllerInterface> | undefined = undefined
  private transitionTask: Promise<void> | undefined = undefined
  private disposeTask: Promise<void> | undefined = undefined
  private closing: boolean = false
  private disposed: boolean = false

  get isSwitching(): boolean {
    return this.transitionTask !== undefined
  }

  get isDisposed(): boolean {
    return this.disposed
  }

  get isClosing(): boolean {
    return this.closing || this.disposed
  }

  bindPlayer(player: PlayerControllerInterface): void { this.policy.bindPlayer(player) }
  syncMedia(player: PlayerControllerInterface): void { this.policy.syncMedia(player) }
  stopAfterCurrent(): void { this.policy.stopAfterCurrent() }
  toggleAbLoop(): boolean { return this.policy.toggleAbLoop() }
  saveAbPoint(context: Context, point: 'A' | 'B' | 'clear'): boolean {
    return this.policy.saveAbPoint(context, point)
  }

  beginClosing(): void {
    this.closing = true
    this.policy.beginClosing()
  }

  async runTransition(operation: () => Promise<void>): Promise<void> {
    if (this.closing || this.disposed) { return }
    if (this.transitionTask) {
      await this.transitionTask
      return
    }
    const task = Promise.resolve().then(async (): Promise<void> => {
      if (!this.isClosing) { await operation() }
    })
    this.transitionTask = task
    try {
      await task
    } finally {
      if (this.transitionTask === task) { this.transitionTask = undefined }
    }
  }

  async dispose(getCurrentPlayer: () => PlayerControllerInterface): Promise<void> {
    if (this.disposed) { return }
    if (this.disposeTask) {
      await this.disposeTask
      return
    }
    this.beginClosing()
    this.policy.dispose()
    const task = this.finishDispose(getCurrentPlayer)
    this.disposeTask = task
    try {
      await task
      this.disposed = true
    } finally {
      if (this.disposeTask === task) { this.disposeTask = undefined }
    }
  }

  private async finishDispose(getCurrentPlayer: () => PlayerControllerInterface): Promise<void> {
    try {
      await this.transitionTask
    } catch (_error) {
      // 切换失败也必须继续释放当前会话。
    }
    const player = getCurrentPlayer()
    player.setEngineSwitchHandler(undefined)
    await player.dispose()
    player.playbackPolicy = undefined
  }

  async switchEngine(currentPlayer: PlayerControllerInterface, targetEngine: string,
    resumePlayback?: boolean): Promise<PlayerControllerInterface> {
    if (this.isClosing) { return currentPlayer }
    if (this.isTargetEngine(currentPlayer, targetEngine)) {
      return currentPlayer
    }
    if (this.switchTask) {
      return await this.switchTask
    }
    const task = this.performSwitch(currentPlayer, targetEngine, resumePlayback)
    this.switchTask = task
    try {
      return await task
    } finally {
      if (this.switchTask === task) {
        this.switchTask = undefined
      }
    }
  }

  private async performSwitch(currentPlayer: PlayerControllerInterface, targetEngine: string,
    resumePlayback?: boolean): Promise<PlayerControllerInterface> {
    const snapshot = PlaybackSessionSnapshot.capture(currentPlayer, resumePlayback)
    currentPlayer.setEngineSwitchHandler(undefined)
    this.policy.detachPlayer(currentPlayer)
    await this.releaseCurrentPlayer(currentPlayer)
    if (this.isClosing) { return currentPlayer }
    const nextPlayer = PlayerControllerFactory.createController(targetEngine)
    snapshot.apply(nextPlayer)
    return nextPlayer
  }

  private async releaseCurrentPlayer(currentPlayer: PlayerControllerInterface): Promise<void> {
    let releaseFinished = false
    let releaseTimeout: number | undefined = undefined
    const releaseTask = currentPlayer.release().then(() => {
      releaseFinished = true
    }).catch((error: Error) => {
      releaseFinished = true
      salmonLogger.addLog(TAG, `旧播放引擎释放失败: ${error.message}`, true)
    })
    try {
      await Promise.race([
        releaseTask,
        new Promise<void>((resolve) => {
          releaseTimeout = setTimeout(resolve, ENGINE_SWITCH_RELEASE_TIMEOUT)
        })
      ])
    } finally {
      if (releaseTimeout !== undefined) { clearTimeout(releaseTimeout) }
    }
    if (!releaseFinished) {
      salmonLogger.addLog(TAG,
        `旧播放引擎释放超过${ENGINE_SWITCH_RELEASE_TIMEOUT}ms，继续切换，新引擎不再等待`, true)
    }
  }

  private isTargetEngine(player: PlayerControllerInterface, targetEngine: string): boolean {
    return targetEngine === PlayerEngine.MPV_PLAYER ? player.isMpvPlayer() : !player.isMpvPlayer()
  }
}
