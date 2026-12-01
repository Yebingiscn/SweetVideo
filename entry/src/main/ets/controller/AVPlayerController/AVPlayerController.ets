import { HiCar } from '../../utils/HiCarUtil'
import { PlayerVideoTracks } from '../PlayerVideoTracks'
import { PlaybackPolicyCallbacks } from '../PlaybackPolicyInterface'
import { NetworkPlayback } from '../../utils/NetworkPlayback'
import { AudioPauseGuard } from '../../utils/AudioPauseGuard'
import { media } from '@kit.MediaKit'
import { avSession, avSession as avSessionManager } from '@kit.AVSessionKit'
import { AudioTrack, SubtitleTrack } from '../../interfaces/AudioTrackInterface'
import ToolsUtil from '../../utils/ToolsUtil'
import { audio } from '@kit.AudioKit'
import { Subtitle3DMode, SubtitleMode } from '../../common/enum/SubtitleMode'
import { VideoMetadata } from '../../interfaces/VideoMetadataInterface'
import { SweetRepeatMode } from '../../common/enum/SweetRepeatMode'
import { AUDIO_TYPE } from '../../common/enum/HDR_TYPE'
import {
  AudioControllerInterface,
  PlayerControllerInterface,
  PlayerEngineSwitchHandler
} from '../PlayerControllerFactory'
import { MpvChapter } from '../MpvController/MpvTypes'
import { salmonLogger } from 'salmonlogger'
import { window } from '@kit.ArkUI'
import { PlayerState } from './AVPlayerState'
import { IMAGE_ANALYZER_CONFIG } from '../../common/Constants'
import { handleScreenDoubleClick } from '../../common/GestureUtil'
import { VideoStartTimeMode } from '../../common/enum/VideoStartTimeMode'
import { PlayerEngine } from '../../common/NavigationCommon'
import Preferences from '../../database/Preferences'
import AVSessionUtil from '../../utils/AVSessionUtil'
import { ThrottleUtil } from '../../utils/DebounceUtil'
import { Setting } from '../../utils/ObservedUtil'
import { PathUtils } from '../../utils/PathUtils'
import PermissionUtil from '../../utils/PermissionUtil'
import PiPWindowUtil from '../../utils/PiPWindowUtil'
import PrivacySpaceUtil from '../../utils/PrivacySpaceUtil'
import VideoInfoUtil from '../../utils/VideoInfoUtil'
import IPTVPlaybackPreflight from '../../utils/IPTVPlaybackPreflight'
import VideoOperateUtil from '../../utils/VideoOperateUtil'
import { WindowUtil } from '../../utils/WindowUtil'
import { fileIo } from '@kit.CoreFileKit'
import { AVPlayerEngineAdapter } from '../engine/AVPlayerEngineAdapter'
import { NativeAVPlayer, NativeBufferingInfo } from '../engine/NativeAVPlayer'
import { AudioEffectConfig } from '../../interfaces/AudioEffectInterface'
import lazy { userData } from '../../component/common/UserLoginComponent'
import { SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit'
import { AVPlayerSubtitleController } from './AVPlayerSubtitleController'
import MediaLibraryService from '../../utils/MediaLibraryService'
import { framePreviewSession } from '../../utils/FFmpegThumbnailUtil'

const TAG = 'AVPlayerController'

@ObservedV2
export class AVPlayerController implements PlayerControllerInterface {
  readonly videoTracks: PlayerVideoTracks = new PlayerVideoTracks(
    async () => {
      const player = this.avPlayer
      if (!player) {
        throw new Error('No active player')
      }
      return await player.getVideoTracks()
    },
    async (id: number): Promise<void> => {
      const player = this.avPlayer
      if (!player) {
        throw new Error('No active player')
      }
      await player.selectVideoTrack(id)
    },
    () => !this.pageExitStarted && this.avPlayer &&
      ['prepared', 'playing', 'paused', 'completed'].includes(this.avPlayer.state) ? this.videoSwitchVersion + 1 : 0)
  readonly audioController: AudioControllerInterface = this
  readonly subtitleController: AVPlayerSubtitleController = new AVPlayerSubtitleController(this,
    () => this.avPlayer, () => this.videoSwitchVersion)
  private audioPauseGuard: AudioPauseGuard = new AudioPauseGuard()
  avSession: avSessionManager.AVSession | undefined = undefined
  surfaceID: string = ''
  @Trace nowPlaying: VideoMetadata | undefined = undefined
  @Trace audioCoverUri: string = ''
  initialPlayTime: number | undefined = undefined
  initialPlaying: boolean | undefined = undefined
  playbackPolicy: PlaybackPolicyCallbacks | undefined = undefined
  @Trace playing: boolean = false
  @Trace networkPlaybackActive: boolean = false
  @Trace networkSpeedText: string = '0 KB/s'
  @Trace networkBufferPercent: number = 0
  @Trace networkCacheDuration: number = 0
  @Trace networkBuffering: boolean = false
  @Trace speed: number = 1.0
  @Trace playTime: number = 0
  @Trace playbackPositionMs: number = 0
  @Trace audioTrack: AudioTrack[] = []
  @Trace subtitleTrack: SubtitleTrack[] = []
  @Trace subtitleTrackSelected: number = -1
  @Trace secondarySubtitleTrackSelected: number = -1
  @Trace volume: number = 0
  @Trace volumeActually: number = 0
  @Trace screenBrightness: number = 0
  @Trace onSwipingVoice: boolean = false
  volumeGestureActive: boolean = false
  private swipingVoiceTimer: number = 0
  @Trace subtitleSelected: SubtitleMode = SubtitleMode.NONE
  @Trace subtitle: string = ''
  @Trace videoMetaDataList: VideoMetadata[] = []
  audioVolumeManager: audio.AudioVolumeManager | null = null
  @Trace isListenVideo: boolean = false
  @Trace screenWidth: number = 0
  @Trace screenHeight: number = 0
  @Trace playAreaHeight: number = 0
  @Trace playAreaWidth: number = 0
  @Trace playbackResolution: string = ''
  @Trace angle: number = 0
  @Trace pixelMap: PixelMap | null = null
  @Trace repeatMode: SweetRepeatMode = SweetRepeatMode.LIST
  @Trace selectedText: string | undefined = '原始比例'
  @Trace onSwiping: boolean = false
  @Trace onSwipingBrightness: boolean = false
  @Trace isSliderPlayTimeChange: boolean = false
  @Trace volumeLoudnessGain: number = 0
  @Trace subtitlePosition: number = Setting.subtitlePosition
  @Trace subtitleSize: number = Number(Setting.subtitleSize)
  @Trace audioChannelMode: number = 0
  @Trace superResolutionState: boolean = false
  @Trace audioTrackSelected: number = 0
  @Trace audioEffectConfig: AudioEffectConfig = new AudioEffectConfig()
  @Trace longPress: boolean = false
  @Trace speedLocked: boolean = false
  @Trace isLock: boolean = false
  @Trace rotationLocked: boolean = false
  @Trace chapterList: MpvChapter[] = []
  @Trace isZoomed: boolean = false
  @Trace isGesturing: boolean = false
  @Trace scaleFactor: number = 1
  @Trace translateX: number = 0
  @Trace translateY: number = 0
  @Trace showControl: boolean = false
  skipHistory: boolean = false
  private smbPlayback: NetworkPlayback = new NetworkPlayback()
  private engineAdapter: AVPlayerEngineAdapter = new AVPlayerEngineAdapter()
  private isSkippingEnding: boolean = false
  private lastAppStorageUpdateTime: number = 0
  private playerState: PlayerState = PlayerState.IDLE
  private pageExitStarted: boolean = false
  private stateChangeResolvers: Map<string, ((value: void) => void)> = new Map()
  private callbackPlayer: NativeAVPlayer | undefined = undefined
  private videoSwitchVersion: number = 0
  private iptvRetryTimer: number = 0
  private iptvRetryCount: number = 0
  private isSwitchingVideo: boolean = false
  private playbackDetailsInitialized: boolean = false
  private framePreviewPrepareTimer: number = 0
  private framePreviewPreparedUri: string = ''
  // 视频帧预览节流控制
  private stateChangeRejectors: Map<string, ((reason: Error) => void)> = new Map()
  private engineSwitchHandler: PlayerEngineSwitchHandler | undefined = undefined
  private listenVideoTask: Promise<void> = Promise.resolve()
  private listenVideoRequestVersion: number = 0
  private videoRecoveryVersion: number = 0
  private videoRecoveryTimer: number = 0
  private videoRecoveryWaiting: boolean = false
  private videoRecoveryStartedAt: number = 0
  private videoRecoverySeekVersion: number = 0
  private desiredPlaybackSpeed: number | undefined = undefined
  private confirmedPlaybackSpeed: number = 1
  private speedRequestVersion: number = 0
  private pendingSpeedRequestVersion: number = 0
  private deferredSpeedConfirmationVersion: number = 0
  private desiredLoudnessGain: number | undefined = undefined
  private confirmedLoudnessGain: number = 0
  private loudnessRequestVersion: number = 0
  private progressSaveRequestVersion: number = 0
  private progressMediaGeneration: number = 0
  private readonly VIDEO_RECOVERY_TIMEOUT_MS: number = 400
  private currentPathStack: NavPathStack | undefined = undefined
  private currentWindowClass: Promise<window.Window | undefined> | undefined = undefined
  private landscapeVideo: boolean = false
  private smartRotationRequestedVersion: number = -1
  private currentXComponentController: XComponentController | undefined = undefined

  get supportsAudioEffects(): boolean {
    return this.avPlayer?.pcmSupported === true
  }

  get surfaceId(): string | null {
    return this.surfaceID
  }

  set surfaceId(value: string | null) {
    if (value !== null) {
      this.surfaceID = value
    }
  }

  private get avPlayer(): NativeAVPlayer | undefined {
    return this.engineAdapter.player
  }

  async applyAudioEffect(config: AudioEffectConfig): Promise<boolean> {
    const player = this.avPlayer
    if (!player) {
      throw new Error(ToolsUtil.getStringResource($r('app.string.play_video_first').id))
    }
    const applied = await player.applyAudioEffect(config)
    return applied && this.engineAdapter.isCurrent(player)
  }

  async create(): Promise<void> {
    if (this.pageExitStarted) {
      return
    }
    try {
      await this.engineAdapter.create()
      if (this.pageExitStarted) {
        await this.engineAdapter.release()
      }
    } catch (error) {
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.playback_exception').id))
      salmonLogger.addLog('avplayer', `create avplayer error: ${error}`, true)
    }
  }


  async initVolumeAndBrightness() {
    let audioManager = audio.getAudioManager()
    this.audioVolumeManager = audioManager.getVolumeManager()
    let volumeList = VideoOperateUtil.getVolume()
    if (this.volume === 0) {
      this.volume = volumeList.get('volume')!
      this.volumeActually = this.volume
    }
    try {
      this.audioVolumeManager.off('streamVolumeChange')
    } catch (_error) {
    }
    clearTimeout(this.swipingVoiceTimer)
    try {
      this.audioVolumeManager.on('streamVolumeChange', audio.StreamUsage.STREAM_USAGE_MOVIE,
        (streamVolumeEvent: audio.StreamVolumeEvent) => {
          clearTimeout(this.swipingVoiceTimer)
          this.onSwipingVoice = true
          this.volumeActually = streamVolumeEvent.volume
          ToolsUtil.startVibration()
          this.swipingVoiceTimer = setTimeout(() => {
            this.swipingVoiceTimer = 0
            if (!this.volumeGestureActive) {
              this.onSwipingVoice = false
            }
          }, 800)
        })
    } catch (error) {
      salmonLogger.addLog(TAG, 'volumeChange error:' + error, true)
    }
    if (this.screenBrightness === 0) {
      this.screenBrightness = await VideoOperateUtil.getScreenBrightness()
    }
  }

  videoStartPlayTime(seekMode: number) {
    switch (seekMode) {
      case VideoStartTimeMode.SEEK_TO_LAST_PLAY_TIME:
        this.seekTime(this.nowPlaying?.last_play || 0)
        break
      case VideoStartTimeMode.SEEK_TO_START_TIME:
        this.seekTime(this.nowPlaying?.start_time || 0)
        break
      case VideoStartTimeMode.SEEK_TO_INTRO_TIME:
        this.seekTime(this.playTime + Number(Setting.skipIntroTime) * 1000)
        break
      case VideoStartTimeMode.SEEK_TO_BEGINNING:
        this.seekTime(0)
        break
      default:
        return
    }
  }

  updatePlaybackSpeed(speed: number): void {
    this.applyPlaybackSpeed(speed).catch(() => {
    })
  }

  getRequestedPlaybackSpeed(): number {
    return this.desiredPlaybackSpeed ?? this.speed
  }

  private parameterRequestActive(player: NativeAVPlayer, switchVersion: number): boolean {
    return !this.pageExitStarted && switchVersion === this.videoSwitchVersion && this.engineAdapter.isCurrent(player)
  }

  private async applyPlaybackSpeed(speed: number): Promise<boolean> {
    if (!Number.isFinite(speed) || speed <= 0) {
      return false
    }
    this.desiredPlaybackSpeed = speed
    const requestVersion = ++this.speedRequestVersion
    const player = this.avPlayer
    const switchVersion = this.videoSwitchVersion
    if (!player || !this.parameterRequestActive(player, switchVersion)) {
      return false
    }
    this.pendingSpeedRequestVersion = requestVersion
    this.deferredSpeedConfirmationVersion = 0
    let submitted: boolean = false
    try {
      await player.setPlaybackRate(speed)
      submitted = true
      if (!this.parameterRequestActive(player, switchVersion) ||
        requestVersion !== this.speedRequestVersion) {
        return false
      }
      // Speed confirmation must not depend on a position query: a startup seek
      // can temporarily make GetCurrentTime fail even after rate was accepted.
      const rate = await player.getPlaybackRate()
      if (!this.parameterRequestActive(player, switchVersion) ||
        requestVersion !== this.speedRequestVersion) {
        return false
      }
      this.confirmedPlaybackSpeed = rate
      this.speed = rate
      AVSessionUtil.updatePlaybackSessionState(this.playing, this.playTime, this.repeatMode, this.speed)
      salmonLogger.addLog(TAG, `倍速同步：期望=${speed}，实际=${rate}`, false)
      return true
    } catch (error) {
      if (!this.parameterRequestActive(player, switchVersion) ||
        requestVersion !== this.speedRequestVersion) {
        return false
      }
      if (submitted) {
        // Preserve the last confirmed display and desired/persisted speed. A
        // rate-done event can confirm later; query failure is not set failure.
        salmonLogger.addLog(TAG, `倍速设置已提交，确认暂不可用：${error}`, true)
      } else {
        this.speed = this.confirmedPlaybackSpeed
        salmonLogger.addLog(TAG, `倍速设置失败：${error}`, true)
        ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.playback_speed_update_failed').id))
      }
      return false
    } finally {
      if (this.pendingSpeedRequestVersion === requestVersion) {
        this.pendingSpeedRequestVersion = 0
        if (this.deferredSpeedConfirmationVersion === requestVersion) {
          this.deferredSpeedConfirmationVersion = 0
          if (this.parameterRequestActive(player, switchVersion) && requestVersion === this.speedRequestVersion) {
            await this.confirmPlaybackSpeed(player)
          }
        }
      }
    }
  }

  private async confirmPlaybackSpeed(player: NativeAVPlayer): Promise<void> {
    const switchVersion = this.videoSwitchVersion
    const requestVersion = this.speedRequestVersion
    if (!this.parameterRequestActive(player, switchVersion)) {
      return
    }
    if (this.pendingSpeedRequestVersion !== 0) {
      this.deferredSpeedConfirmationVersion = this.pendingSpeedRequestVersion
      return
    }
    try {
      const rate = await player.getPlaybackRate()
      if (!this.parameterRequestActive(player, switchVersion) || requestVersion !== this.speedRequestVersion ||
        this.pendingSpeedRequestVersion !== 0) {
        return
      }
      this.confirmedPlaybackSpeed = rate
      this.speed = rate
      AVSessionUtil.updatePlaybackSessionState(this.playing, this.playTime, this.repeatMode, this.speed)
    } catch (error) {
      if (this.parameterRequestActive(player, switchVersion) && requestVersion === this.speedRequestVersion) {
        salmonLogger.addLog(TAG, `倍速确认失败：${error}`, true)
      }
    }
  }

  private invalidateParameterRequests(): void {
    this.speedRequestVersion++
    this.loudnessRequestVersion++
    this.pendingSpeedRequestVersion = 0
    this.deferredSpeedConfirmationVersion = 0
    this.confirmedPlaybackSpeed = 1
    this.confirmedLoudnessGain = 0
  }

  private invalidateProgressRequests(): void {
    this.progressMediaGeneration++
    this.progressSaveRequestVersion++
  }

  private get completedHistoryPositionMs(): number | undefined {
    return this.isSkippingEnding || this.isInState(PlayerState.COMPLETED) ?
      (this.nowPlaying?.time || this.playTime || this.playbackPositionMs) : undefined
  }

  async savePlaybackProgress(): Promise<void> {
    const item = this.nowPlaying
    const player = this.avPlayer
    if (!item || !player || this.skipHistory || !['playing', 'paused', 'completed'].includes(player.state)) {
      return
    }
    const date = item.date
    const uri = item.uri
    const requestVersion = ++this.progressSaveRequestVersion
    const mediaGeneration = this.progressMediaGeneration
    const completePosition = this.completedHistoryPositionMs
    let position = completePosition ?? this.playbackPositionMs
    if (completePosition === undefined) {
      try {
        position = (await player.getPlaybackSnapshot()).positionMs
      } catch (error) {
        salmonLogger.addLog(TAG, `读取播放进度失败，使用已确认进度：${position}，${error}`, true)
      }
    }
    // 允许同一媒体的退出收尾；切换媒体或引擎后，旧查询不能写入新会话。
    if (this.avPlayer !== player || this.nowPlaying?.date !== date || this.nowPlaying?.uri !== uri ||
      requestVersion !== this.progressSaveRequestVersion || mediaGeneration !== this.progressMediaGeneration) {
      return
    }
    position = this.completedHistoryPositionMs ?? position
    MediaLibraryService.saveVideoPlayTimeIfNeed(position, item, false, PathUtils.appContext!)
    const cached = AppStorage.get('nowPlayingData') as (number | VideoMetadata | boolean)[] | undefined
    const cachedVideo = cached?.[1] as VideoMetadata | undefined
    if (cachedVideo?.date === date && cachedVideo?.uri === uri && this.avPlayer === player &&
      this.nowPlaying?.date === date && this.nowPlaying?.uri === uri &&
      requestVersion === this.progressSaveRequestVersion && mediaGeneration === this.progressMediaGeneration) {
      AppStorage.setOrCreate('nowPlayingData', [position, item, this.skipHistory])
    }
  }

  async syncForegroundPlaybackParameters(): Promise<void> {
    const player = this.avPlayer
    const switchVersion = this.videoSwitchVersion
    const mediaGeneration = this.progressMediaGeneration
    if (!player || !['prepared', 'playing', 'paused', 'completed'].includes(player.state) ||
      !this.parameterRequestActive(player, switchVersion)) {
      return
    }
    // 手动听视频及关闭后台播放的场景也需要恢复参数，但不更改视频轨开关。
    await this.applyPlaybackSpeed(this.getRequestedPlaybackSpeed())
    if (!this.parameterRequestActive(player, switchVersion) || mediaGeneration !== this.progressMediaGeneration) {
      return
    }
    await this.applyLoudnessGain(this.desiredLoudnessGain ?? this.volumeLoudnessGain, false)
  }

  async getAudioTrackList(): Promise<void> {
    const player = this.avPlayer
    if (!player) {
      return
    }
    const switchVersion = this.videoSwitchVersion
    const tracks = await VideoOperateUtil.getAudioTracks(player)
    if (!this.parameterRequestActive(player, switchVersion)) {
      return
    }
    this.audioTrack = tracks
    const metadata = this.nowPlaying
    if (metadata && metadata.audio_type !== AUDIO_TYPE.AUDIO_VIVID &&
      tracks.some(track => track.mime?.split('/')[1]?.toLowerCase() === 'av3a')) {
      metadata.audio_type = AUDIO_TYPE.AUDIO_VIVID
      if (PathUtils.appContext) {
        MediaLibraryService.saveData(PathUtils.appContext, metadata, { audioType: AUDIO_TYPE.AUDIO_VIVID })
      }
    }
  }

  selectAudioTrack(index: number) {
    this.avPlayer?.selectTrack(index)?.catch(() => {
      salmonLogger.addLog(TAG, 'selectTrack error', true)
    })
    AVSessionUtil.updatePlaybackSessionState(this.playing, this.playTime, this.repeatMode, this.speed)
  }

  selectAudioTrackByIndex(index: number): void {
    if (index >= 0 && index < this.audioTrack.length) {
      this.selectAudioTrack(this.audioTrack[index].index)
    }
  }

  getAudioTrackCount(): number {
    return this.audioTrack.length
  }

  private async restoreAudioTrackPreference(player: NativeAVPlayer, switchVersion: number): Promise<void> {
    this.audioTrack = []
    this.audioTrackSelected = 0
    const index = this.nowPlaying?.audio_track_id
    // AVPlayer already starts with the first audio track that has data.
    if (index === undefined || !Number.isInteger(index) || index <= 0) {
      return
    }
    await this.getAudioTrackList()
    if (!this.parameterRequestActive(player, switchVersion) || player.state !== 'prepared' ||
      index >= this.audioTrack.length) {
      return
    }
    try {
      await player.selectTrack(this.audioTrack[index].index)
      if (this.parameterRequestActive(player, switchVersion)) {
        this.audioTrackSelected = index
        salmonLogger.addLog(TAG, `起播前已恢复音轨 ${index}`)
      }
    } catch (error) {
      if (this.parameterRequestActive(player, switchVersion)) {
        salmonLogger.addLog(TAG, `起播前恢复音轨 ${index} 失败：${(error as Error).message}`, true)
      }
    }
  }

  async release(): Promise<void> {
    this.playbackResolution = ''
    this.cancelIptvRetry()
    this.iptvRetryCount = 0
    this.invalidateProgressRequests()
    this.invalidateParameterRequests()
    this.videoTracks.reset()
    this.cancelFramePreviewPreparation()
    framePreviewSession.cancelRequests(this)
    this.audioPauseGuard.cancel()
    this.audioCoverUri = ''
    this.smbPlayback.close()
    AVSessionUtil.unbindPlayer(this)
    this.avSession = undefined
    this.currentPathStack = undefined
    this.currentWindowClass = undefined
    this.currentXComponentController = undefined
    this.listenVideoRequestVersion++
    this.cancelVideoRecovery()
    this.videoSwitchVersion++
    this.subtitleController.clear()
    this.isSwitchingVideo = false
    const player = this.avPlayer
    if (!player) {
      await this.engineAdapter.release()
      return
    }
    this.transitionTo(PlayerState.RELEASING)
    AppStorage.delete('nowPlayingData')
    await this.engineAdapter.release(() => {
      this.clearAudioVolumeSubscription()
      this.clearPlayerSubscriptions(player)
    })
    this.transitionTo(PlayerState.IDLE)
  }

  async reset(): Promise<void> {
    this.playbackResolution = ''
    this.audioEffectConfig = new AudioEffectConfig()
    this.invalidateProgressRequests()
    this.invalidateParameterRequests()
    this.videoTracks.reset()
    this.cancelFramePreviewPreparation()
    framePreviewSession.cancelRequests(this)
    this.audioPauseGuard.cancel()
    this.subtitleController.clear(this.avPlayer)
    this.cancelVideoRecovery()
    if (!this.isSwitchingVideo) {
      this.transitionTo(PlayerState.IDLE)
    }
    await this.engineAdapter.reset()
  }

  prepare() {
    const audioOnly = this.nowPlaying !== undefined && !VideoInfoUtil.hasVideoTrack(this.nowPlaying)
    this.avPlayer?.prepare(audioOnly)?.catch(() => {
      salmonLogger.addLog(TAG, 'prepare error', true)
    })
  }

  pause() {
    this.audioPauseGuard.cancel()
    this.pausePlayback()
  }

  private pausePlayback(): void {
    if (this.isInState(PlayerState.LOADING) || this.isInState(PlayerState.PREPARING)) {
      this.initialPlaying = false
      return
    }
    PiPWindowUtil.disableAutoStart()
    this.avPlayer?.pause()?.catch(() => {
      salmonLogger.addLog(TAG, `pause error`, true)
    })
  }

  pauseForBackground(): void {
    this.audioPauseGuard.cancel()
    if (this.isInState(PlayerState.LOADING) || this.isInState(PlayerState.PREPARING)) {
      // AVPlayer 在 prepared 后会自动调用 play，记录该意图可防止退后台期间又开始播放。
      this.initialPlaying = false
      return
    }
    if (this.playing) {
      this.pause()
    }
  }

  play() {
    if (this.pageExitStarted) {
      return
    }
    this.audioPauseGuard.cancel()
    PiPWindowUtil.enableAutoStart()
    this.avPlayer?.play()?.catch(() => {
      salmonLogger.addLog(TAG, `play error`, true)
    })
  }

  setListenVideoStatus(): Promise<boolean> {
    const targetMuted = this.isListenVideo
    const player = this.avPlayer
    const requestVersion = ++this.listenVideoRequestVersion
    if (targetMuted) {
      this.cancelVideoRecovery()
    }
    if (!player) {
      if (targetMuted) {
        this.isListenVideo = false
      }
      salmonLogger.addLog(TAG, '设置听视频失败：播放器未创建', true)
      return Promise.resolve(false)
    }
    const operation = this.listenVideoTask.then(async (): Promise<boolean> => {
      if (requestVersion !== this.listenVideoRequestVersion || !this.engineAdapter.isCurrent(player) ||
        this.isListenVideo !== targetMuted) {
        return false
      }
      try {
        if (player.state !== 'prepared' && player.state !== 'playing' &&
          player.state !== 'paused' && player.state !== 'completed') {
          if (targetMuted) {
            this.isListenVideo = false
          }
          return false
        }
        await player.setMediaMuted(media.MediaType.MEDIA_TYPE_VID, targetMuted)
        if (requestVersion !== this.listenVideoRequestVersion || !this.engineAdapter.isCurrent(player) ||
          this.isListenVideo !== targetMuted) {
          return false
        }
        salmonLogger.addLog(TAG, `视频听视频设置完成：${targetMuted}`, false)
        return true
      } catch (error) {
        if (requestVersion === this.listenVideoRequestVersion && this.isListenVideo === targetMuted) {
          this.isListenVideo = !targetMuted
        }
        salmonLogger.addLog(TAG, `设置听视频失败：${error}`, true)
        return false
      }
    })
    this.listenVideoTask = operation.then((): void => {
    }, (): void => {
    })
    return operation
  }

  async restoreVideoAfterBackground(): Promise<void> {
    const player = this.avPlayer
    if (!player || !this.isListenVideo) {
      return
    }
    if (!VideoInfoUtil.hasVideoTrack(this.nowPlaying)) {
      // 纯音频不会产生 startRenderFrame。这里只恢复视频轨静音状态，
      // 不进入首帧超时兜底，避免对正在播放的音频执行一次无意义的 seek。
      this.cancelVideoRecovery()
      this.isListenVideo = false
      const restored = await this.setListenVideoStatus()
      if (restored) {
        await this.restorePlaybackParameters(player, this.videoRecoveryVersion)
      }
      salmonLogger.addLog(TAG, '纯音频返回前台，已跳过画面恢复', false)
      return
    }
    this.clearVideoRecoveryTimer()
    const recoveryVersion = ++this.videoRecoveryVersion
    this.videoRecoveryWaiting = true
    this.videoRecoveryStartedAt = Date.now()
    this.isListenVideo = false
    const restored = await this.setListenVideoStatus()
    if (!restored || recoveryVersion !== this.videoRecoveryVersion ||
      !this.engineAdapter.isCurrent(player) || this.isListenVideo) {
      if (recoveryVersion === this.videoRecoveryVersion) {
        this.cancelVideoRecovery()
      }
      return
    }
    await this.restorePlaybackParameters(player, recoveryVersion)
    if (recoveryVersion !== this.videoRecoveryVersion || !this.engineAdapter.isCurrent(player) ||
      this.isListenVideo) {
      return
    }
    // 暂停时不会持续送出新首帧，不能把正常暂停误判成画面卡住后执行 seek。
    if (player.state !== 'playing') {
      this.cancelVideoRecovery()
      return
    }
    if (!this.videoRecoveryWaiting) {
      return
    }
    this.videoRecoveryTimer = setTimeout(() => {
      this.forceVideoRecovery(recoveryVersion, player).catch((error: Error) => {
        salmonLogger.addLog(TAG, `后台画面恢复失败：${error}`, true)
      })
    }, this.VIDEO_RECOVERY_TIMEOUT_MS)
  }

  cancelSubscribe() {
    this.release().catch(() => {
      salmonLogger.addLog(TAG, 'cancelSubscribe error', true)
    })
  }

  playAdjacentVideo(repeatMode: SweetRepeatMode,
    direction: 'previous' | 'next'): VideoMetadata | undefined {
    return VideoOperateUtil.computeAdjacentVideo(this.videoMetaDataList, this.nowPlaying, repeatMode, direction)
  }

  togglePlayback() {
    this.playing ? this.pause() : this.play()
  }

  backForward() {
    this.seekTime(this.playTime - Number(Setting.fastForwardSeconds) * 1000)
  }

  fastForward() {
    this.seekTime(this.playTime + Number(Setting.fastForwardSeconds) * 1000)
  }

  seekTime(seekTime: number) {
    const player = this.avPlayer
    if (!player || this.pageExitStarted || !Number.isFinite(seekTime)) {
      return
    }
    const positionMs = Math.max(0, Math.round(seekTime))
    this.playbackPolicy?.onSeek(positionMs)
    if (this.pageExitStarted || !this.engineAdapter.isCurrent(player)) {
      return
    }
    player.seek(positionMs, media.SeekMode.SEEK_CLOSEST)
  }

  setABLoop(): boolean {
    // System AVPlayer uses the session's shared seek-based AB loop.
    return false
  }

  finishAtEnding(): void {
    const pathStack = this.currentPathStack
    if (this.pageExitStarted || !pathStack || this.isSkippingEnding) {
      return
    }
    this.saveCompletedPlayback()
    this.playNextVideoProcess(pathStack, this.currentWindowClass, this.currentXComponentController)
      .catch((error: Error) => salmonLogger.addLog(TAG, `片尾切换失败: ${error.message}`, true))
  }

  saveCompletedPlayback(): void {
    const item = this.nowPlaying
    if (!item) {
      return
    }
    if (!this.isInState(PlayerState.COMPLETED)) {
      this.isSkippingEnding = true
    }
    const position = this.completedHistoryPositionMs ?? this.playbackPositionMs
    AppStorage.setOrCreate('nowPlayingData', [position, item, this.skipHistory])
    try {
      MediaLibraryService.saveVideoPlayTimeIfNeed(position, item, this.skipHistory, PathUtils.appContext!)
    } catch (error) {
      salmonLogger.addLog(TAG, `保存播放完成进度失败：${error}`, true)
    }
  }

  startImageAnalyzer(xComponentController: XComponentController) {
    salmonLogger.addLog(TAG, "开始启动图像分析器", false)
    xComponentController.startImageAnalyzer(IMAGE_ANALYZER_CONFIG)?.catch(() => {
      salmonLogger.addLog(TAG, `启动图像分析器错误`, true)
    })
  }

  async initAVSession() {
    const switchVersion = this.videoSwitchVersion
    const video = this.nowPlaying
    if (this.pageExitStarted || !video) {
      return
    }
    AVSessionUtil.applyAudioConcurrencyMode()
    const session = await AVSessionUtil.getAVSession()
    if (this.pageExitStarted || switchVersion !== this.videoSwitchVersion || video !== this.nowPlaying) {
      return
    }
    if (!session) {
      salmonLogger.addLog(TAG, 'AVSession初始化失败：session或视频数据不可用', true)
      return
    }
    this.avSession = session
    this.setSessionListener()
    if (!AVSessionUtil.isPlayerBound(session, this)) {
      return
    }
    await AVSessionUtil.setSessionInfo(video, () => this.playbackPositionMs, this)
    if (this.pageExitStarted || switchVersion !== this.videoSwitchVersion || video !== this.nowPlaying ||
      !AVSessionUtil.isPlayerBound(session, this)) {
      return
    }
    AVSessionUtil.updatePlaybackSessionState(this.playing, this.playTime, this.repeatMode, this.speed)
  }

  setSessionListener(): void {
    AVSessionUtil.bindPlayer(this.avSession, this, {
      play: (): void => this.play(),
      pause: (): void => this.pause(),
      seek: (position: number): void => this.seekTime(position),
      fastForward: (): void => this.fastForward(),
      rewind: (): void => this.backForward(),
      outputDeviceChange: (state: avSession.ConnectionState,
        device: avSession.OutputDeviceInfo) => {
        if (state === avSession.ConnectionState.STATE_CONNECTED &&
          device.devices.some(item => item.castCategory === avSession.AVCastCategory.CATEGORY_REMOTE)) {
          this.pause()
        }
      },
      setLoopMode: (mode: avSession.LoopMode) => {
        this.repeatMode = AVSessionUtil.getRepeatModeFromAvSession(mode)
        this.repeatMode = VideoOperateUtil.getRepeatMode(this.repeatMode)
        AVSessionUtil.updatePlaybackSessionState(this.playing, this.playTime, this.repeatMode, this.speed)
      },
      playNext: () => this.playAdjacentVideoFromSession('next'),
      playPrevious: () => this.playAdjacentVideoFromSession('previous')
    })
  }

  async playNextVideoProcess(pathStack: NavPathStack, windowClass?: Promise<window.Window | undefined>,
    xComponentController?: XComponentController, overrideRepeatMode?: SweetRepeatMode): Promise<void> {
    salmonLogger.addLog(TAG, "开始播放下一个视频前置流程", false)
    const effectiveRepeatMode = overrideRepeatMode ?? this.repeatMode
    const nextItem = this.playAdjacentVideo(effectiveRepeatMode, 'next')
    salmonLogger.addLog(TAG, "获取下一个视频项", false)
    if (nextItem) {
      salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "存在下一个视频，开始播放", false)
      await this.playChooseVideo(nextItem, pathStack, windowClass, xComponentController)
    } else if (overrideRepeatMode !== undefined) {
      // Manual controls supply an override; automatic EOF/outro callers omit it.
      salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, '手动切集已到列表末尾，保留播放页', false)
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.no_next_item').id),
        ToolsUtil.TOAST_SHORT_MS)
    } else {
      salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "无下一个视频，播放结束", false)
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.play_finished_auto_exit').id))
      pathStack.pop()
    }
    salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "播放下一个视频前置流程完成", false)
  }

  async playPreviousVideoProcess(pathStack: NavPathStack, windowClass?: Promise<window.Window | undefined>,
    xComponentController?: XComponentController, overrideRepeatMode?: SweetRepeatMode): Promise<void> {
    salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "开始播放上一个视频前置流程", false)
    const effectiveRepeatMode = overrideRepeatMode ?? this.repeatMode
    const previousItem = this.playAdjacentVideo(effectiveRepeatMode, 'previous')
    if (previousItem) {
      await this.playChooseVideo(previousItem, pathStack, windowClass, xComponentController)
    } else {
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.no_previous_item').id),
        ToolsUtil.TOAST_SHORT_MS)
    }
    salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "播放上一个视频前置流程完成", false)
  }

  async playChooseVideo(item: VideoMetadata, pathStack: NavPathStack,
    windowClass?: Promise<window.Window | undefined>, xComponentController?: XComponentController): Promise<void> {
    this.cancelIptvRetry()
    if (item.date !== this.nowPlaying?.date || item.uri !== this.nowPlaying?.uri ||
      this.playerState === PlayerState.ERROR) {
      this.iptvRetryCount = 0
    }
    framePreviewSession.cancelRequests(this)
    salmonLogger.addLog(TAG, "开始播放选择的视频", false)
    this.audioPauseGuard.cancel()
    const switchVersion = ++this.videoSwitchVersion
    this.isSwitchingVideo = true
    try {
      try {
        await this.savePlaybackProgress()
      } catch (error) {
        salmonLogger.addLog(TAG, `切换视频时保存进度失败：${error}`, true)
      }

      this.pixelMap = null
      this.audioCoverUri = ''
      const player = this.avPlayer
      if (player) {
        await this.engineAdapter.waitForReset(player)
      }
      if (this.engineAdapter.isReleasing() || (player && !this.engineAdapter.isCurrent(player))) {
        salmonLogger.addLog(TAG, "播放器正在释放，取消切换视频", true)
        return
      }
      this.subtitleController.clear(player)

      this.transitionTo(PlayerState.LOADING)
      await this.reset()
      if (!this.isVideoSwitchActive(switchVersion) || (player && !this.engineAdapter.isCurrent(player))) {
        salmonLogger.addLog(TAG, "播放器生命周期已变化，取消加载新视频", true)
        return
      }
      if (!this.avPlayer) {
        salmonLogger.addLog(TAG, "reset后avPlayer为空，重新创建播放器", true)
        await this.init()
        if (xComponentController) {
          this.setPlayerCallback(pathStack, xComponentController, windowClass)
        }
      }
      const loadingPlayer = this.avPlayer
      if (!loadingPlayer || !this.isVideoSwitchActive(switchVersion, loadingPlayer)) {
        salmonLogger.addLog(TAG, "播放器已失效，取消加载新视频", false)
        return
      }
      this.playbackPositionMs = 0
      if (!item.is_iptv_live && !PrivacySpaceUtil.getPrivacyMode()) {
        const findResult = Preferences.findVideoByDate(PathUtils.appContext!, item.date)
        const latestItem = findResult[0]
        const videoList = findResult[1]
        if (latestItem && videoList.length > 0) {
          this.videoMetaDataList = videoList
          this.nowPlaying = latestItem
        } else {
          this.nowPlaying = item as VideoMetadata
        }
        salmonLogger.addLog(TAG, "更新播放列表数据完成", false)
      } else {
        this.nowPlaying = item as VideoMetadata
      }
      salmonLogger.addLog(TAG, "设置当前播放视频完成", false)
      this.playbackPolicy?.onMediaChanged()
      if (!this.isVideoSwitchActive(switchVersion, loadingPlayer)) {
        return
      }

      const loaded = await this.loadAndPrepare(pathStack!, windowClass!, loadingPlayer, switchVersion)
      if (!loaded) {
        salmonLogger.addLog(TAG, "视频切换已取消，跳过后续初始化", false)
        return
      }
      salmonLogger.addLog(TAG, "获取播放数据完成", false)
      await this.initAVSession()
      salmonLogger.addLog(TAG, "播放选择视频流程完成", false)
    } catch (e) {
      if (switchVersion !== this.videoSwitchVersion) {
        salmonLogger.addLog(TAG, "播放器生命周期已变化，忽略已取消切换的异常: " + e, false)
        return
      }
      salmonLogger.addLog(TAG, "播放选择视频失败: " + e, true)
      this.transitionTo(PlayerState.ERROR)
    } finally {
      if (switchVersion === this.videoSwitchVersion) {
        this.isSwitchingVideo = false
        this.isSkippingEnding = false
      }
    }
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  async getData(pathStack?: NavPathStack, windowClass?: Promise<window.Window | undefined>) {
    salmonLogger.addLog(TAG, "开始获取播放数据", false)
    this.transitionTo(PlayerState.PREPARING)
    try {
      if (this.avPlayer) {
        try {
          await this.prepareSourceAccess()
          if (this.pageExitStarted) {
            return
          }
          await this.setPlayerSource(this.avPlayer)
        } catch (error) {
          salmonLogger.addLog(TAG, "打开视频文件失败：" + error, true)
          ToolsUtil.showToast(
            ToolsUtil.getStringResource($r('app.string.video_open_failed_invalid').id, String(error)),
            ToolsUtil.TOAST_LONG_MS)
          pathStack && pathStack.pop()
          return
        }
        if (this.pageExitStarted) {
          return
        }
        this.setRotation()
        salmonLogger.addLog(TAG, "计算播放区域尺寸完成", false)
        await this.applyVideoOrientation(windowClass)
      } else {
        salmonLogger.addLog(TAG, "avPlayer为空，无法设置fdSrc", true)
      }
    } catch (error) {
      const errorText = '视频加载失败。原因是：' + error
      ToolsUtil.showToast(errorText, ToolsUtil.TOAST_LONG_MS)
      salmonLogger.addLog(TAG, errorText, true)
      pathStack && pathStack.pop()
    }
    PiPWindowUtil.updateContentSize()
    salmonLogger.addLog(TAG, "获取播放数据完成", false)
  }

  setRotation() {
    salmonLogger.addLog(TAG, "开始执行setRotation方法", false)
    if (!this.nowPlaying) {
      return
    }
    salmonLogger.addLog(TAG, "开始计算播放区域尺寸", false)
    const nowWidth = this.avPlayer && this.avPlayer.width > 0 ? this.avPlayer.width : this.nowPlaying.size[0]
    const nowHeight = this.avPlayer && this.avPlayer.height > 0 ? this.avPlayer.height : this.nowPlaying.size[1]
    if (![nowWidth, nowHeight, this.screenWidth, this.screenHeight].every((size: number) =>
    Number.isFinite(size) && size > 0)) {
      return
    }
    this.landscapeVideo = VideoOperateUtil.isLandscapeVideo(nowWidth, nowHeight, this.selectedText)
    const aspectRatioNow = nowWidth / nowHeight
    const screenAspectRatio = this.screenWidth / this.screenHeight
    if (aspectRatioNow > screenAspectRatio) {
      this.playAreaWidth = this.screenWidth
      this.playAreaHeight = this.playAreaWidth * (nowHeight / nowWidth)
    } else {
      this.playAreaHeight = this.screenHeight
      this.playAreaWidth = this.playAreaHeight * (nowWidth / nowHeight)
    }
    VideoInfoUtil.saveOriginalVideoWidthAndHeight(this.playAreaWidth, this.playAreaHeight)
    this.applyScreenExtend()
    salmonLogger.addLog(TAG, "setRotation方法执行完成", false)
  }

  async init(): Promise<void> {
    await this.create()
  }

  setLoudnessGain(loudnessGain: number, persist: boolean = true): void {
    this.applyLoudnessGain(loudnessGain, persist).catch(() => {
    })
  }

  private async applyLoudnessGain(loudnessGain: number, persist: boolean = true): Promise<boolean> {
    if (!Number.isFinite(loudnessGain)) {
      return false
    }
    const gain = Math.max(-90, Math.min(24, loudnessGain))
    this.desiredLoudnessGain = gain
    const requestVersion = ++this.loudnessRequestVersion
    const player = this.avPlayer
    const switchVersion = this.videoSwitchVersion
    if (persist && PathUtils.appContext) {
      Preferences.saveLoudnessGain(PathUtils.appContext, gain)
    }
    if (!player) {
      this.volumeLoudnessGain = gain
      return false
    }
    if (!this.parameterRequestActive(player, switchVersion)) {
      return false
    }
    try {
      await player.setLoudnessGain(gain)
      if (!this.parameterRequestActive(player, switchVersion) ||
        requestVersion !== this.loudnessRequestVersion) {
        return false
      }
      this.confirmedLoudnessGain = gain
      this.volumeLoudnessGain = gain
      salmonLogger.addLog(TAG, `响度同步完成：${gain}dB`, false)
      return true
    } catch (error) {
      if (!this.parameterRequestActive(player, switchVersion) ||
        requestVersion !== this.loudnessRequestVersion) {
        return false
      }
      this.volumeLoudnessGain = this.confirmedLoudnessGain
      salmonLogger.addLog(TAG, `设置响度失败：${error}`, true)
      return false
    }
  }

  private async restorePlaybackParameters(player: NativeAVPlayer, recoveryVersion: number): Promise<void> {
    const switchVersion = this.videoSwitchVersion
    const mediaGeneration = this.progressMediaGeneration
    const speed = this.desiredPlaybackSpeed ?? this.speed
    if (recoveryVersion !== this.videoRecoveryVersion || !this.parameterRequestActive(player, switchVersion)) {
      return
    }
    await this.applyPlaybackSpeed(speed)
    if (recoveryVersion !== this.videoRecoveryVersion || !this.parameterRequestActive(player, switchVersion) ||
      mediaGeneration !== this.progressMediaGeneration) {
      return
    }
    await this.applyLoudnessGain(this.desiredLoudnessGain ?? this.volumeLoudnessGain, false)
  }

  setSubtitlePosition(position: number): void {
    this.subtitlePosition = Math.max(5, Math.min(100, Math.round(position)))
  }

  setSubtitleSize(size: number): void {
    this.subtitleSize = Math.max(14, Math.min(48, Math.round(size)))
  }

  setAudioChannelMode(_mode: number): void {
  }

  async setAVPlayerProperties() {
    this.avPlayer!.surfaceId = this.surfaceID
    if (Setting.superResolutionState) {
      this.avPlayer?.setPlaybackStrategy({
        preferredBufferDurationForPlaying: 20,
        showFirstFrameOnPrepare: true,
        enableSuperResolution: true,
        preferredHdr: true
      })?.catch(() => {
        salmonLogger.addLog(TAG, "设置播放策略失败", true)
      })
      this.setSuperResolutionState(true)
    }
    this.subtitleController.registerSubtitleListener()
    this.subtitleController.setExternalSubtitle(this.nowPlaying!)
    this.registerAudioInterruptListener()
  }

  registerAudioInterruptListener() {
    const player = this.avPlayer
    if (!player) {
      return
    }
    player.on('audioInterrupt', (interruptEvent: audio.InterruptEvent) => {
      if (!this.engineAdapter.isCurrent(player) || this.isInState(PlayerState.RELEASING) ||
        this.isInState(PlayerState.IDLE)) {
        return
      }
      if (interruptEvent.hintType !== audio.InterruptHint.INTERRUPT_HINT_RESUME) {
        switch (interruptEvent.hintType) {
          case audio.InterruptHint.INTERRUPT_HINT_PAUSE:
            this.audioPauseGuard.interrupt(this.playing, true)
            this.pausePlayback()
            break
          case audio.InterruptHint.INTERRUPT_HINT_STOP:
            this.audioPauseGuard.interrupt(this.playing, false)
            this.pausePlayback()
            break
          case audio.InterruptHint.INTERRUPT_HINT_DUCK:
            salmonLogger.addLog(TAG, 'Audio interrupted: ducked', false)
            break
          case audio.InterruptHint.INTERRUPT_HINT_UNDUCK:
            salmonLogger.addLog(TAG, 'Audio interrupted: unducked', false)
            break
          default:
            break
        }
      } else if (interruptEvent.forceType === audio.InterruptForceType.INTERRUPT_SHARE) {
        switch (interruptEvent.hintType) {
          case audio.InterruptHint.INTERRUPT_HINT_RESUME:
            const token = this.audioPauseGuard.beginResume()
            if (this.isInState(PlayerState.PAUSED) && this.audioPauseGuard.completeResume(token)) {
              this.play()
            } else {
              this.audioPauseGuard.resumeFailed(token)
            }
            break
          default:
            break
        }
      }
    })
  }

  setSuperResolutionState(enable: boolean) {
    this.avPlayer?.setSuperResolution(enable)
      .then(() => {
        this.superResolutionState = enable
      })
      ?.catch(() => {
        ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.super_resolution_unsupported').id))
        this.superResolutionState = false
        salmonLogger.addLog(TAG, "设置超分失败", true)
      })
    this.avPlayer?.setVideoWindowSize(1920, 1080)
    ?.catch(() => {
      salmonLogger.addLog(TAG, "设置超分至目标分辨率失败", true)
    })
    this.avPlayer?.on('superResolutionChanged', (enabled: boolean) => {
      this.superResolutionState = enabled
      ToolsUtil.showToast(enabled ? '视频超分辨率已开启' : '视频超分辨率已被关闭')
    })
  }

  onScreenDoubleClick(tapX: number): void {
    handleScreenDoubleClick(tapX, this.screenWidth,
      (): void => this.togglePlayback(),
      (): void => this.backForward(),
      (): void => this.fastForward())
  }

  syncPreparedMetadata(player: NativeAVPlayer): void {
    const metadata = this.nowPlaying
    if (!metadata || !this.engineAdapter.isCurrent(player)) {
      return
    }
    const duration = Number.isFinite(player.duration) && player.duration > 0 ? player.duration : 0
    const hasSize = player.width > 0 && player.height > 0
    this.playbackResolution = VideoInfoUtil.getPlaybackResolutionLabel(player.width, player.height)
    const needsDuration = metadata.time <= 0 && duration > 0
    const needsSize = hasSize && metadata.size[0] <= 1 && metadata.size[1] <= 1
    if (!needsDuration && !needsSize) {
      return
    }
    if (needsDuration) {
      metadata.time = duration
    }
    if (needsSize) {
      metadata.size = [player.width, player.height]
    }
    if (PathUtils.appContext) {
      MediaLibraryService.saveData(PathUtils.appContext, metadata, {
        totalTime: duration || undefined,
        size: needsSize ? metadata.size : undefined
      })
    }
    if (needsSize) {
      this.setRotation()
    }
    salmonLogger.addLog(TAG, `回填系统播放器元数据: time=${metadata.time}, size=${metadata.size}`, false)
  }

  setPlayerCallback(pathStack: NavPathStack, xComponentController?: XComponentController,
    windowClass?: Promise<window.Window | undefined>) {
    this.currentPathStack = pathStack
    this.currentXComponentController = xComponentController
    this.currentWindowClass = windowClass
    const player = this.avPlayer
    if (!player) {
      return
    }
    if (this.callbackPlayer === player) {
      return
    }
    this.callbackPlayer = player
    player.on('error', (error) => {
      if (!this.engineAdapter.isCurrent(player)) {
        return
      }
      salmonLogger.addLog(TAG,
        `AVPlayer错误: code=${error.code}, message=${error.message}, state=${player.state}`, true)
    })
    player.on('startRenderFrame', () => {
      this.handleStartRenderFrame(player)
    })
    player.on('videoSizeChange', () => {
      if (this.pageExitStarted || !this.engineAdapter.isCurrent(player)) {
        return
      }
      this.playbackResolution = VideoInfoUtil.getPlaybackResolutionLabel(player.width, player.height)
      this.setRotation()
      PiPWindowUtil.updateContentSize()
    })
    player.on('timeUpdate', async (duration) => {
      if (this.pageExitStarted || !this.engineAdapter.isCurrent(player)) {
        return
      }
      this.playbackPositionMs = duration
      if (!this.onSwiping) {
        ThrottleUtil.throttle('playTime', () => {
          this.playTime = duration
        }, 100)
      }
      const now = Date.now()
      if (now - this.lastAppStorageUpdateTime >= 200) {
        this.lastAppStorageUpdateTime = now
        AppStorage.setOrCreate('nowPlayingData',
          [this.completedHistoryPositionMs ?? this.playbackPositionMs, this.nowPlaying!, this.skipHistory])
      }
      this.subtitleController.updatePlaybackTime(duration)
      if (this.nowPlaying?.is_iptv_live || this.playbackPolicy?.onPosition(duration) || this.pageExitStarted ||
        !this.engineAdapter.isCurrent(player)) {
        return
      }
      const totalTime = this.nowPlaying?.time ?? 0
      const startTime = this.nowPlaying?.start_time
      const endTime = VideoInfoUtil.getEndingPosition(this.nowPlaying)
      const skipIntroMs = Number(Setting.skipIntroTime) * 1000
      const skipOutroSeconds = VideoInfoUtil.hasVideoTrack(this.nowPlaying) ? Number(Setting.skipOutroTime) : 0
      const skipOutroMs = skipOutroSeconds * 1000
      // 单视频片尾跳过：片尾<=总时长 且 片尾>片头（片头+片尾<=总时长）
      if (endTime != null && endTime > 0 && (totalTime <= 0 || endTime <= totalTime)
        && (startTime == null || startTime <= 0 || endTime > startTime)
        && duration >= endTime && this.repeatMode !== SweetRepeatMode.SINGLE
        && !this.isSkippingEnding) {
        this.saveCompletedPlayback()
        salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG,
          `检测到视频片尾，准备播放下一个视频，满足条件为: endTime: ${endTime}, repeatMode: ${this.repeatMode}, duration: ${duration}`,
          false)
        await this.playNextVideoProcess(pathStack, windowClass, xComponentController)
        this.setPlayerCallback(pathStack, xComponentController, windowClass)
        ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.skipped_video_ending').id),
          ToolsUtil.TOAST_SHORT_MS)
      }
      // 全局片尾跳过：片尾<=总时长 且 片头+片尾<=总时长
      if (skipOutroSeconds > 0 && (endTime == null || endTime === 0)) {
        if (totalTime > 0 && skipOutroMs <= totalTime && skipIntroMs + skipOutroMs <= totalTime
          && duration >= totalTime - skipOutroMs && this.repeatMode !== SweetRepeatMode.SINGLE
          && !this.isSkippingEnding) {
          this.saveCompletedPlayback()
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG,
            `检测到视频片尾（全局），准备播放下一个视频，满足条件为: skipOutroTime: ${skipOutroSeconds}s, totalTime: ${totalTime}, duration: ${duration}`,
            false)
          await this.playNextVideoProcess(pathStack, windowClass, xComponentController)
          this.setPlayerCallback(pathStack, xComponentController, windowClass)
          ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.skipped_outro').id),
            ToolsUtil.TOAST_SHORT_MS)
        }
      }
    })

    player.on('seekDone', (percent) => {
      if (this.pageExitStarted || !this.engineAdapter.isCurrent(player)) {
        return
      }
      this.playbackPositionMs = percent
      this.playbackPolicy?.onSeekDone(percent)
      salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "播放器跳转完成", false)
      this.playTime = percent
      if (this.videoRecoverySeekVersion !== 0 && this.videoRecoverySeekVersion === this.videoRecoveryVersion) {
        const recoveryVersion = this.videoRecoverySeekVersion
        this.videoRecoverySeekVersion = 0
        this.restorePlaybackParameters(player, recoveryVersion).catch(() => {
        })
      }
      AVSessionUtil.updatePlaybackSessionState(this.playing, this.playTime, this.repeatMode, this.speed)
      if (!this.playing) {
        this.startImageAnalyzer(xComponentController!)
      }
    })

    player.on('playbackRateDone', (_rate: number) => {
      // 回调没有请求编号，查询队列中的真实值，避免旧完成通知覆盖较新的选择。
      this.confirmPlaybackSpeed(player).catch(() => {
      })
    })

    player.on('audioOutputDeviceChangeWithInfo', (data: audio.AudioStreamDeviceChangeInfo) => {
      if (this.engineAdapter.isCurrent(player) &&
        data.changeReason === audio.AudioStreamDeviceChangeReason.REASON_OLD_DEVICE_UNAVAILABLE) {
        this.audioPauseGuard.cancel()
        if (this.playing || this.isInState(PlayerState.LOADING) || this.isInState(PlayerState.PREPARING)) {
          salmonLogger.addLog(TAG, 'Audio output device unavailable, pausing', false)
          this.pause()
        }
      }
    })

    player.onMetricsEvent((info: Array<media.AVMetricsEvent>) => {
      if (info && info.length > 0) {
        salmonLogger.addLog(TAG, `metrics event: ${JSON.stringify(info)}`, false)
      }
    })

    player.on('effectChanged', (config: AudioEffectConfig) => {
      if (!this.pageExitStarted && this.engineAdapter.isCurrent(player)) {
        this.audioEffectConfig = config
      }
    })
    player.on('effectError', (error) => {
      if (!this.pageExitStarted && this.engineAdapter.isCurrent(player)) {
        ToolsUtil.showToast(error.message)
      }
    })
    player.on('bufferingUpdate', (info: NativeBufferingInfo) => {
      if (!this.engineAdapter.isCurrent(player)) {
        return
      }
      if (info.type === 1) {
        this.networkBuffering = true
      }
      if (info.type === 2) {
        this.networkBuffering = false
      }
      if (info.type === 3) {
        this.networkBufferPercent = info.value
      }
      if (info.type === 4) {
        this.networkCacheDuration = info.value / 1000
      }
    })

    player.on('stateChange', async (state) => {
      if (this.pageExitStarted) {
        return
      }
      const eventSwitchVersion = this.videoSwitchVersion
      salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG,
        `AVPlayer原生状态变更: ${state}, 应用状态: ${PlayerState[this.playerState]}`, false)
      if (!this.engineAdapter.isCurrent(player)) {
        salmonLogger.addLog(TAG, `忽略已失效播放器的状态回调: ${state}`, false)
        return
      }
      switch (state) {
        case 'initialized':
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "进入initialized状态", false)
          if (this.avPlayer) {
            await this.setAVPlayerProperties()
            if (!this.parameterRequestActive(player, eventSwitchVersion)) {
              return
            }
            this.prepare()
          }
          break
        case 'prepared':
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "进入prepared状态", false)
          // NativeAVPlayer 按顺序执行命令，先恢复响度再播放，避免起播时短暂使用默认值。
          this.applyLoudnessGain(this.desiredLoudnessGain ?? Preferences.getLoudnessGain(PathUtils.appContext!), false)
            .catch(() => {
            })
          this.syncPreparedMetadata(player)
          try {
            player.audioInterruptMode = AVSessionUtil.getInterruptMode()
          } catch (error) {
            salmonLogger.addLog(TAG, `设置音频中断模式失败: ${error}`, true)
          }
          this.transitionTo(PlayerState.PREPARING)
          this.playbackDetailsInitialized = false
          await this.restoreAudioTrackPreference(player, eventSwitchVersion)
          if (!this.parameterRequestActive(player, eventSwitchVersion)) {
            return
          }
          const isLive = this.nowPlaying?.is_iptv_live === true
          const policyHandledReady = !isLive && (this.playbackPolicy?.onReady() ?? false)
          if (this.pageExitStarted || !this.engineAdapter.isCurrent(player)) {
            return
          }
          if (isLive || policyHandledReady) {
            this.initialPlayTime = undefined
          } else if (this.initialPlayTime !== undefined) {
            const resumeTime = this.initialPlayTime
            this.initialPlayTime = undefined
            this.seekTime(resumeTime)
            salmonLogger.addLog(TAG, `切换引擎后恢复播放进度: ${resumeTime}`, false)
          } else {
            const seekMode = VideoOperateUtil.getVideoStartPlayTimeMode(this.nowPlaying!)
            salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG,
              `恢复播放进度: last_play=${this.nowPlaying?.last_play}, time=${this.nowPlaying?.time}, start_time=${this.nowPlaying?.start_time}, seekMode=${seekMode}`,
              false)
            this.videoStartPlayTime(seekMode)
          }
          this.updatePlaybackSpeed(this.getRequestedPlaybackSpeed())
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "已下发播放速度设置", false)
          this.play()
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "开始播放视频", false)
          this.showControl = false

          this.isSliderPlayTimeChange = false
          this.onSwiping = false
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "界面控制状态重置完成", false)
          break
        case 'completed': {
          const liveChannel = this.nowPlaying
          if (liveChannel?.is_iptv_live) {
            this.reconnectIptvAfterCompletion(player, liveChannel, pathStack, windowClass, xComponentController)
            break
          }
          if (this.isSkippingEnding || this.playbackPolicy?.onCompleted() || this.pageExitStarted ||
            !this.engineAdapter.isCurrent(player)) {
            break
          }
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "进入completed状态", false)
          this.transitionTo(PlayerState.COMPLETED)
          this.playTime = this.nowPlaying?.time || this.playTime
          this.saveCompletedPlayback()
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "保存视频播放时间完成", false)
          if (this.repeatMode === SweetRepeatMode.SINGLE) {
            salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "单曲循环模式，重新开始播放", false)
            this.play()
            this.seekTime(0)
          } else {
            salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "播放下一视频", false)
            await this.playNextVideoProcess(pathStack, windowClass, xComponentController)
            this.setPlayerCallback(pathStack, xComponentController, windowClass)
          }
          break
        }
        case 'playing':
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "进入playing状态", false)
          this.transitionTo(PlayerState.PLAYING)
          this.playing = true
          IPTVPlaybackPreflight.recordPlayback(this.nowPlaying)
          if (!VideoInfoUtil.hasVideoTrack(this.nowPlaying)) {
            this.scheduleFramePreviewPreparation(player)
          }
          const shouldPauseAfterSwitch = this.initialPlaying === false
          this.initialPlaying = undefined
          await this.initAVSession()
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "初始化AVSession完成", false)
          this.initializePlaybackDetails(player, pathStack)
          AVSessionUtil.updatePlaybackSessionState(this.playing, this.playTime, this.repeatMode, this.speed)
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "更新播放会话状态完成", false)
          xComponentController!.stopImageAnalyzer()
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "停止图像分析器完成", false)
          if (shouldPauseAfterSwitch) {
            this.pause()
          }
          break
        case 'paused':
          if (this.isSwitchingVideo) {
            salmonLogger.addLog(TAG, '切换视频期间忽略 reset 产生的 paused 回调', false)
            break
          }
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "进入paused状态", false)
          this.transitionTo(PlayerState.PAUSED)
          this.playing = false
          this.savePlaybackProgress()
            .catch((error: Error) => salmonLogger.addLog(TAG, `保存暂停进度失败：${error}`, true))
          AVSessionUtil.updatePlaybackSessionState(this.playing, this.playTime, this.repeatMode, this.speed)
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "更新播放会话状态为暂停完成", false)
          setTimeout(() => {
            this.startImageAnalyzer(xComponentController!)
          }, 100)
          break
        case 'released':
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "进入released状态", false)
          this.transitionTo(PlayerState.RELEASING)
          this.playing = false
          AVSessionUtil.updatePlaybackSessionState(this.playing, this.playTime, this.repeatMode, this.speed)
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "更新播放会话状态为释放完成", false)
          break
        case 'idle':
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG,
            `进入idle状态, 应用状态: ${PlayerState[this.playerState]}`, false)
          if (this.isSwitchingVideo || this.isInState(PlayerState.LOADING) || this.isInState(PlayerState.IDLE)
            || this.isInState(PlayerState.PREPARING)) {
            salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "正在加载、空闲或准备中，跳过idle状态释放", false)
          } else {
            await this.release()
            salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "释放播放器资源完成", false)
          }
          break
        case 'error':
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "进入error状态", false)
          this.transitionTo(PlayerState.ERROR)
          try {
            await framePreviewSession.release()
            await this.requestEngineSwitch(PlayerEngine.MPV_PLAYER, 'AVPlayer state error', true)
            salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "执行播放错误处理完成", false)
          } catch (error) {
            salmonLogger.addLog(TAG, `AVPlayer error fallback failed: ${error}`, true)
          }
          salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "释放播放器资源完成", false)
          break
      }
    })

  }

  private cancelIptvRetry(): void {
    clearTimeout(this.iptvRetryTimer)
    this.iptvRetryTimer = 0
  }

  private reconnectIptvAfterCompletion(player: NativeAVPlayer, channel: VideoMetadata, pathStack: NavPathStack,
    windowClass?: Promise<window.Window | undefined>, xComponentController?: XComponentController): void {
    if (this.pageExitStarted || !this.engineAdapter.isCurrent(player) || this.playerState === PlayerState.ERROR ||
      this.playerState === PlayerState.COMPLETED) {
      return
    }
    if (this.playbackPositionMs >= 30000) {
      this.iptvRetryCount = 0
    }
    if (this.iptvRetryCount >= 2) {
      salmonLogger.addLog(TAG, 'IPTV 直播流结束，已停止重连', true)
      this.transitionTo(PlayerState.ERROR)
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.video_load_failed_logged').id),
        ToolsUtil.TOAST_LONG_MS)
      return
    }
    this.transitionTo(PlayerState.COMPLETED)
    AVSessionUtil.updatePlaybackSessionState(false, this.playTime, this.repeatMode, this.speed)
    const version = this.videoSwitchVersion
    const attempt = ++this.iptvRetryCount
    salmonLogger.addLog(TAG, `IPTV 直播流结束，准备重连当前频道 attempt=${attempt}`, false)
    this.iptvRetryTimer = setTimeout(() => {
      this.iptvRetryTimer = 0
      if (version === this.videoSwitchVersion && this.playerState === PlayerState.COMPLETED &&
        !this.pageExitStarted && this.nowPlaying === channel && this.engineAdapter.isCurrent(player)) {
        void this.playChooseVideo(channel, pathStack, windowClass, xComponentController)
      }
    }, 750 * attempt)
  }

  getAdjacentSubtitleOffset(direction: 'prev' | 'next', currentOffset: number): number | undefined {
    return VideoOperateUtil.getAdjacentSubtitleOffset(this.playTime, currentOffset, direction)
  }

  saveSubtitlePreferenceForCurrentVideo(
    subtitleVisibility: Visibility,
    isAIAsrShown: boolean,
    subtitle3DMode: Subtitle3DMode,
    selectionChanged?: boolean
  ): void {
    MediaLibraryService.saveSubtitlePreference(
      this.nowPlaying, this.subtitleSelected, this.subtitleTrackSelected,
      subtitleVisibility, isAIAsrShown, subtitle3DMode, selectionChanged
    )
  }

  isMpvPlayer(): boolean {
    return false
  }

  getWindowClass(): Promise<window.Window | undefined> | undefined {
    return undefined
  }

  prepareIfNeeded(): void {
  }

  onPlayerReady(): void {
    this.initVolumeAndBrightness().catch((err: Error) => {
      salmonLogger.addLog(TAG, 'initVolumeAndBrightness failed: ' + err, true)
    })
  }

  savePlayerSpeed(context: Context): void {
    const requestedSpeed = this.getRequestedPlaybackSpeed()
    Preferences.saveVideoSpeed(context,
      (VideoInfoUtil.videoSpeedListAll.includes(requestedSpeed) ? requestedSpeed : 1) + 'x')
  }

  onDisappearSaveSubtitlePreference(subtitleVisibility: Visibility, isAIAsrShown: boolean,
    subtitle3DMode: Subtitle3DMode): void {
    this.saveSubtitlePreferenceForCurrentVideo(subtitleVisibility, isAIAsrShown, subtitle3DMode)
  }

  onDisappearCleanup(): void {
  }

  async dispose(): Promise<void> {
    AppStorage.delete('nowPlayingData')
    await framePreviewSession.release()
    await this.release()
  }

  async onDisappearRelease(): Promise<void> {
    await this.dispose()
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  async onSurfaceLoad(xComponentController: XComponentController, pathStack: NavPathStack,
    windowClass?: Promise<window.Window | undefined>): Promise<void> {
    if (this.pageExitStarted) {
      return
    }
    const switchVersion = this.videoSwitchVersion
    const source = this.nowPlaying?.uri
    this.surfaceId = xComponentController.getXComponentSurfaceId()
    try {
      await Promise.all([this.prepareSourceAccess(), this.init()])
      if (this.pageExitStarted || switchVersion !== this.videoSwitchVersion || source !== this.nowPlaying?.uri) {
        return
      }
      this.setPlayerCallback(pathStack, xComponentController, windowClass)
      this.transitionTo(PlayerState.PREPARING)
      if (this.avPlayer) {
        await this.setPlayerSource(this.avPlayer)
      }
    } catch (error) {
      if (this.pageExitStarted || switchVersion !== this.videoSwitchVersion || source !== this.nowPlaying?.uri) {
        return
      }
      salmonLogger.addLog(TAG, "打开视频文件失败：" + error, true)
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.video_open_failed_invalid').id, String(error)),
        ToolsUtil.TOAST_LONG_MS)
      pathStack.pop()
      return
    }
    if (this.pageExitStarted || switchVersion !== this.videoSwitchVersion || source !== this.nowPlaying?.uri) {
      return
    }
    this.setRotation()
    await this.applyVideoOrientation(windowClass)
    if (this.pageExitStarted || switchVersion !== this.videoSwitchVersion) {
      return
    }
    await PiPWindowUtil.createPipController(xComponentController, this)
    if (this.pageExitStarted || switchVersion !== this.videoSwitchVersion) {
      return
    }
    try {
      await this.waitForState(PlayerState.PLAYING, 10000)
    } catch (e) {
      if (this.pageExitStarted || switchVersion !== this.videoSwitchVersion) {
        return
      }
      salmonLogger.addLog(TAG, "onSurfaceLoad等待PLAYING状态超时，降级到MPV: " + e, true)
      try {
        await framePreviewSession.release()
        await this.requestEngineSwitch(PlayerEngine.MPV_PLAYER, 'AVPlayer start timeout', true)
      } catch (error) {
        salmonLogger.addLog(TAG, `AVPlayer timeout fallback failed: ${error}`, true)
      }
    }
  }

  onOsdSurfaceLoad(_surfaceId: string, _surfaceWidth: number, _surfaceHeight: number): void {
  }

  onOsdSurfaceDestroy(_surfaceId: string): void {
  }

  restoreSpeedAfterLongPress(lastSpeed: number): void {
    this.updatePlaybackSpeed(lastSpeed)
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  async restoreSystemBars(windowClass?: Promise<window.Window | undefined>): Promise<void> {
    if (canIUse('SystemCapability.Window.SessionManager')) {
      (await windowClass)?.setSpecificSystemBarEnabled('status', true).catch(() => {
        salmonLogger.addLog(TAG, "设置状态栏失败", true)
      })
      ;
      (await windowClass)?.setSpecificSystemBarEnabled('navigationIndicator', true).catch(() => {
        salmonLogger.addLog(TAG, "设置导航指示器失败", true)
      })
    }
  }

  onWillDisappearCleanup(): void {
    if (this.pageExitStarted) {
      return
    }
    this.cancelIptvRetry()
    this.invalidateParameterRequests()
    this.pageExitStarted = true
    this.videoTracks.reset()
    this.cancelFramePreviewPreparation()
    this.videoSwitchVersion++
    this.listenVideoRequestVersion++
    this.cancelVideoRecovery()
    try {
      // 退出暂停也要取消待恢复播放、禁用自动画中画，并保留加载状态保护。
      this.pause()
    } catch (error) {
      salmonLogger.addLog(TAG, `退出时暂停视频失败: ${error}`, true)
    } finally {
      clearTimeout(this.swipingVoiceTimer)
      this.swipingVoiceTimer = 0
      this.volumeGestureActive = false
      this.onSwipingVoice = false
    }
  }

  async onWillDisappearRelease(_windowClass?: Promise<window.Window | undefined>): Promise<void> {
    await this.dispose()
  }

  hasChapterSupport(): boolean {
    return false
  }

  onMetricsEvent(callback: (info: Array<media.AVMetricsEvent>) => void): void {
    this.avPlayer?.onMetricsEvent(callback)
  }

  offMetricsEvent(callback?: (info: Array<media.AVMetricsEvent>) => void): void {
    this.avPlayer?.offMetricsEvent(callback)
  }

  seekToChapter(_chapterIndex: number): void {
  }

  async exitPlayback(timeout: number): Promise<void> {
    ToolsUtil.showToast(timeout > 0 ? '到设定的时间了，已自动退出' : '已退出')
    await this.reset()
  }

  toggleListenVideo(): void {
    this.isListenVideo = !this.isListenVideo
    this.isListenVideo ? ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.listen_video_on').id)) :
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.listen_video_off').id))
    this.setListenVideoStatus().catch((error: Error) => {
      salmonLogger.addLog(TAG, `切换只听视频模式失败：${error}`, true)
    })
  }

  getXComponentId(): string | undefined {
    return undefined
  }

  getLibraryName(): string | undefined {
    return undefined
  }

  getOsdVisibility(): boolean {
    return false
  }

  setEngineSwitchHandler(handler: PlayerEngineSwitchHandler | undefined): void {
    this.engineSwitchHandler = handler
  }

  async requestEngineSwitch(targetEngine: string, reason: string, resumePlayback?: boolean): Promise<void> {
    if (!this.engineSwitchHandler) {
      salmonLogger.addLog(TAG, `Ignore engine switch without handler: ${reason}`, true)
      return
    }
    return this.engineSwitchHandler(targetEngine, reason, resumePlayback)
  }

  private handleStartRenderFrame(player: NativeAVPlayer): void {
    if (this.pageExitStarted || !this.engineAdapter.isCurrent(player)) {
      return
    }
    this.scheduleFramePreviewPreparation(player)
    if (!this.videoRecoveryWaiting) {
      return
    }
    const elapsed = Date.now() - this.videoRecoveryStartedAt
    this.videoRecoveryWaiting = false
    this.clearVideoRecoveryTimer()
    salmonLogger.addLog(TAG, `后台恢复首帧已送出，耗时：${elapsed}ms`, false)
  }

  private scheduleFramePreviewPreparation(player: NativeAVPlayer): void {
    const uri = this.nowPlaying?.uri
    if (this.pageExitStarted || !this.engineAdapter.isCurrent(player) || !uri ||
      !Setting.showFrameImgStatus || ToolsUtil.isNetworkUrl(uri) || this.framePreviewPreparedUri === uri ||
      this.framePreviewPrepareTimer) {
      return
    }
    const switchVersion = this.videoSwitchVersion
    // 首帧送出后再让出一个渲染周期，避免预览文件打开与起播抢占。
    this.framePreviewPrepareTimer = setTimeout(() => {
      this.framePreviewPrepareTimer = 0
      if (this.pageExitStarted || switchVersion !== this.videoSwitchVersion ||
        !this.engineAdapter.isCurrent(player) || uri !== this.nowPlaying?.uri) {
        return
      }
      this.framePreviewPreparedUri = uri
      framePreviewSession.prepare(uri).catch((error: Error) => {
        if (switchVersion === this.videoSwitchVersion && uri === this.framePreviewPreparedUri) {
          this.framePreviewPreparedUri = ''
        }
        salmonLogger.addLog(TAG, `初始化帧预览失败: ${error.message}`, true)
      })
    }, 64)
  }

  private cancelFramePreviewPreparation(): void {
    clearTimeout(this.framePreviewPrepareTimer)
    this.framePreviewPrepareTimer = 0
    this.framePreviewPreparedUri = ''
  }

  private async forceVideoRecovery(recoveryVersion: number, player: NativeAVPlayer): Promise<void> {
    if (recoveryVersion !== this.videoRecoveryVersion || !this.videoRecoveryWaiting ||
      !this.engineAdapter.isCurrent(player) || this.isListenVideo) {
      return
    }
    this.videoRecoveryTimer = 0
    if (!VideoInfoUtil.hasVideoTrack(this.nowPlaying)) {
      salmonLogger.addLog(TAG, '当前媒体已切换为纯音频，取消后台画面同步', false)
      return
    }
    try {
      const snapshot = await player.getPlaybackSnapshot()
      if (recoveryVersion !== this.videoRecoveryVersion || !this.engineAdapter.isCurrent(player) ||
        this.isListenVideo || !this.videoRecoveryWaiting || !snapshot.playing || this.pageExitStarted) {
        return
      }
      this.videoRecoveryWaiting = false
      const recoveryTime = snapshot.positionMs
      this.videoRecoverySeekVersion = recoveryVersion
      await player.seekAsync(recoveryTime, media.SeekMode.SEEK_CLOSEST)
      salmonLogger.addLog(TAG, `后台恢复首帧超时，已同步到当前位置：${recoveryTime}`, false)
    } catch (error) {
      this.videoRecoverySeekVersion = 0
      this.videoRecoveryWaiting = false
      salmonLogger.addLog(TAG, `后台恢复画面同步失败：${error}`, true)
    }
  }

  private clearVideoRecoveryTimer(): void {
    if (this.videoRecoveryTimer !== 0) {
      clearTimeout(this.videoRecoveryTimer)
      this.videoRecoveryTimer = 0
    }
  }

  private cancelVideoRecovery(): void {
    this.videoRecoveryVersion++
    this.videoRecoverySeekVersion = 0
    this.videoRecoveryWaiting = false
    this.clearVideoRecoveryTimer()
  }

  private playAdjacentVideoFromSession(direction: 'previous' | 'next'): void {
    const pathStack = this.currentPathStack
    if (!pathStack) {
      salmonLogger.addLog(TAG, `无法响应系统${direction === 'next' ? '下一首' : '上一首'}：播放页上下文未就绪`, true)
      return
    }
    const repeatMode = VideoOperateUtil.getManualNavigationRepeatMode(this.repeatMode)
    const task = direction === 'next' ?
      this.playNextVideoProcess(pathStack, this.currentWindowClass, this.currentXComponentController, repeatMode) :
      this.playPreviousVideoProcess(pathStack, this.currentWindowClass, this.currentXComponentController, repeatMode)
    task.catch((error: Error) => {
      salmonLogger.addLog(TAG,
        `系统${direction === 'next' ? '下一首' : '上一首'}执行失败：${error.message}`, true)
    })
  }


  private clearAudioVolumeSubscription(): void {
    try {
      this.audioVolumeManager?.off('streamVolumeChange')
      this.audioVolumeManager = null
      salmonLogger.addLog(TAG, "取消音量监听完成", false)
    } catch (error) {
      salmonLogger.addLog(TAG, `取消音量监听错误 ${error}`, true)
    }
  }

  private clearPlayerSubscription(action: () => void, eventName: string): void {
    try {
      action()
    } catch (error) {
      salmonLogger.addLog(TAG, `取消${eventName}监听错误 ${error}`, true)
    }
  }

  private clearPlayerSubscriptions(player: NativeAVPlayer): void {
    // 先移除状态回调，避免 reset/release 的状态通知再次进入销毁流程。
    this.clearPlayerSubscription(() => player.off('stateChange'), 'stateChange')
    this.clearPlayerSubscription(() => player.off('error'), 'error')
    this.clearPlayerSubscription(() => player.off('timeUpdate'), 'timeUpdate')
    this.clearPlayerSubscription(() => player.off('startRenderFrame'), 'startRenderFrame')
    this.clearPlayerSubscription(() => player.off('videoSizeChange'), 'videoSizeChange')
    this.clearPlayerSubscription(() => player.off('seekDone'), 'seekDone')
    this.clearPlayerSubscription(() => player.off('playbackRateDone'), 'playbackRateDone')
    this.clearPlayerSubscription(() => player.off('audioOutputDeviceChangeWithInfo'),
      'audioOutputDeviceChangeWithInfo')
    this.clearPlayerSubscription(() => player.off('audioInterrupt'), 'audioInterrupt')
    this.clearPlayerSubscription(() => player.off('superResolutionChanged'), 'superResolutionChanged')
    // subtitleUpdate 会进入系统的 SetSubtitleCbDfxStatus，必须在 reset 开始前调用。
    this.clearPlayerSubscription(() => this.subtitleController.clear(player), 'subtitleUpdate')
    this.clearPlayerSubscription(() => player.offMetricsEvent(), 'metricsEvent')
    this.clearPlayerSubscription(() => player.off('effectChanged'), 'effectChanged')
    this.clearPlayerSubscription(() => player.off('effectError'), 'effectError')
    this.clearPlayerSubscription(() => player.off('bufferingUpdate'), 'bufferingUpdate')
    if (this.callbackPlayer === player) {
      this.callbackPlayer = undefined
    }
    salmonLogger.addLog(TAG, "取消播放器监听完成", false)
  }

  private initializePlaybackDetails(player: NativeAVPlayer, pathStack: NavPathStack): void {
    if (this.playbackDetailsInitialized) {
      return
    }
    this.playbackDetailsInitialized = true
    Promise.all([
      this.videoTracks.refresh().catch(() => salmonLogger.addLog(TAG, '获取视频轨道失败', true)),
      this.audioTrack.length === 0 ? this.getAudioTrackList() : Promise.resolve(),
      this.subtitleController.getSubtitleTrackList(),
      this.initVolumeAndBrightness()
    ]).then(() => {
      if (!this.engineAdapter.isCurrent(player)) {
        return
      }
      this.subtitleController.restoreInnerSubtitlePreference(this.nowPlaying!)
      salmonLogger.addLog(pathStack?.getAllPathName()[0] ?? TAG, "获取音频和字幕轨道完成", false)
    }).catch((error: Error) => {
      if (this.engineAdapter.isCurrent(player)) {
        this.playbackDetailsInitialized = false
        salmonLogger.addLog(TAG, `初始化音频和字幕轨道失败: ${error.message}`, true)
      }
    })
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  private async applyVideoOrientation(windowClass?: Promise<window.Window | undefined>): Promise<void> {
    if (!windowClass) {
      return
    }
    const switchVersion = this.videoSwitchVersion
    const player = this.avPlayer
    const targetWindow = await windowClass
    if (this.pageExitStarted || HiCar.enabled || !targetWindow || !player ||
      switchVersion !== this.videoSwitchVersion ||
      this.engineAdapter.isReleasing() || !this.engineAdapter.isCurrent(player)) {
      return
    }
    this.landscapeVideo ? WindowUtil.enableLandscapeMultiWindow(windowClass) :
      WindowUtil.disableLandscapeMultiWindow(windowClass)
    if (this.rotationLocked || !Setting.smartRotation || !this.landscapeVideo || this.screenWidth <= 0 ||
      this.screenHeight <= this.screenWidth || this.smartRotationRequestedVersion === switchVersion) {
      return
    }
    // 同一播放请求只发起一次旋转，旧请求不能影响新视频。
    this.smartRotationRequestedVersion = switchVersion
    const proportion = this.screenHeight / this.screenWidth
    const orientation = proportion > (16 / 10) ? window.Orientation.AUTO_ROTATION_LANDSCAPE :
      window.Orientation.AUTO_ROTATION_RESTRICTED
    try {
      await targetWindow.setPreferredOrientation(orientation)
    } catch (error) {
      if (this.videoSwitchVersion === switchVersion) {
        this.smartRotationRequestedVersion = -1
      }
      salmonLogger.addLog(TAG, '设置窗口方向失败: ' + error, true)
    }
  }

  private applyScreenExtend() {
    const size = VideoOperateUtil.calcScreenExtendSize(this.selectedText, this.screenWidth, this.screenHeight)
    if (size) {
      this.playAreaWidth = size[0]
      this.playAreaHeight = size[1]
    }
  }

  private transitionTo(newState: PlayerState): void {
    const oldState = this.playerState
    if (oldState === newState) {
      return
    }
    salmonLogger.addLog(TAG, `播放器状态转换: ${PlayerState[oldState]} -> ${PlayerState[newState]}`, false)
    this.playerState = newState
    const key = PlayerState[newState]
    const resolver = this.stateChangeResolvers.get(key)
    if (resolver) {
      resolver()
      this.stateChangeResolvers.delete(key)
      this.stateChangeRejectors.delete(key)
    }
    if (newState === PlayerState.ERROR) {
      this.stateChangeResolvers.forEach((_, k) => {
        const rejector = this.stateChangeRejectors.get(k)
        if (rejector) {
          rejector(new Error(`播放器进入错误状态，等待${k}被取消`))
        }
      })
      this.stateChangeResolvers.clear()
      this.stateChangeRejectors.clear()
    }
  }

  private waitForState(targetState: PlayerState, timeoutMs: number = 10000): Promise<void> {
    if (this.playerState === targetState) {
      return Promise.resolve()
    }
    return new Promise<void>((resolve, reject) => {
      const key = PlayerState[targetState]
      this.stateChangeResolvers.set(key, resolve)
      this.stateChangeRejectors.set(key, reject)
      setTimeout(() => {
        if (this.stateChangeResolvers.has(key)) {
          this.stateChangeResolvers.delete(key)
          this.stateChangeRejectors.delete(key)
          reject(new Error(`等待状态${key}超时`))
        }
      }, timeoutMs)
    })
  }

  private isInState(state: PlayerState): boolean {
    return this.playerState === state
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  private async loadAndPrepare(pathStack: NavPathStack, windowClass: Promise<window.Window | undefined> | undefined,
    player: NativeAVPlayer, switchVersion: number): Promise<boolean> {
    if (!this.isVideoSwitchActive(switchVersion, player)) {
      return false
    }
    framePreviewSession.cancelRequests(this)
    try {
      await this.prepareSourceAccess()
      if (!this.isVideoSwitchActive(switchVersion, player)) {
        return false
      }
      this.transitionTo(PlayerState.PREPARING)
      await this.setPlayerSource(player)
    } catch (error) {
      if (!this.isVideoSwitchActive(switchVersion, player)) {
        salmonLogger.addLog(TAG, "播放器生命周期已变化，取消设置视频源", false)
        return false
      }
      salmonLogger.addLog(TAG, "打开视频文件失败：" + error, true)
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.video_open_failed_invalid').id, String(error)),
        ToolsUtil.TOAST_LONG_MS)
      pathStack.pop()
      throw new Error(ToolsUtil.getStringResource($r('app.string.open_video_file_failed').id, String(error)))
    }
    this.setRotation()
    salmonLogger.addLog(TAG, "计算播放区域尺寸完成", false)
    await this.applyVideoOrientation(windowClass)
    if (!this.isVideoSwitchActive(switchVersion, player)) {
      return false
    }
    PiPWindowUtil.updateContentSize()
    salmonLogger.addLog(TAG, "fdSrc设置完成，等待PLAYING状态", false)
    await this.waitForState(PlayerState.PLAYING, 10000)
    return this.isVideoSwitchActive(switchVersion, player)
  }

  private async setPlayerSource(player: NativeAVPlayer): Promise<void> {
    try {
      const source = this.nowPlaying?.uri
      const uri = source ? await this.smbPlayback.resolve(source) : undefined
      if (this.pageExitStarted || !this.engineAdapter.isCurrent(player) || source !== this.nowPlaying?.uri) {
        return
      }
      this.audioCoverUri = VideoInfoUtil.getCachedAudioCoverUri(this.nowPlaying)
      if (!uri) {
        throw new Error(ToolsUtil.getStringResource($r('app.string.video_address_empty').id))
      }
      this.invalidateProgressRequests()
      this.invalidateParameterRequests()
      this.playbackResolution = ''
      const context = PathUtils.appContext
      const remembered = context && userData.isVip ? Preferences.getAudioEffectConfig(context) : new AudioEffectConfig()
      // The system player handles playback speed separately from pitch shift.
      remembered.tempo = 1
      this.audioEffectConfig = new AudioEffectConfig()
      player.restoreAudioEffect(remembered.supportsSystemPlayer() ? remembered : this.audioEffectConfig)
      if (!ToolsUtil.isNetworkUrl(uri)) {
        const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY)
        try {
          await player.setFdSource(file.fd)
        } finally {
          fileIo.closeSync(file)
        }
        return
      }
      const headers =
        this.smbPlayback.headers(this.nowPlaying?.network_http_headers, this.nowPlaying?.network_custom_headers,
          this.nowPlaying?.network_user_agent)
      await player.setUrlSource(uri, headers)
    } catch (e) {
      // Let loadAndPrepare handle failure; do not leave it waiting for a state that cannot arrive.
      throw new Error(`设置系统播放器媒体源失败：${e}`)
    }
  }

  private isVideoSwitchActive(switchVersion: number, player?: NativeAVPlayer): boolean {
    return !this.pageExitStarted && this.isSwitchingVideo && switchVersion === this.videoSwitchVersion &&
      !this.engineAdapter.isReleasing() && (!player || this.engineAdapter.isCurrent(player))
  }

  private async prepareSourceAccess(): Promise<void> {
    const uri = this.nowPlaying?.uri
    if (!uri) {
      throw new Error(ToolsUtil.getStringResource($r('app.string.video_address_empty').id))
    }
    await Promise.all([
      PermissionUtil.activatePermission(uri),
      this.smbPlayback.resolve(uri)
    ])
  }
}
