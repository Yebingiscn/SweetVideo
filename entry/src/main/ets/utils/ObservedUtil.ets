import { BackgroundColorMode } from '../common/enum/BackgroundColorMode'
import { CoverLayoutMode, ListDisplayMode } from '../common/enum/DisplayMode'
import { MpvDecodingMethod, MpvGpuApi } from '../controller/MpvController/MpvTypes'
import { UIUtils } from '@kit.ArkUI'
import { SubtitlePreferredLanguage } from '../common/enum/SubtitleLanguage'
import { PLAYER_CONTROLS_LAYOUT_VERSION, PlayerControlsLayoutConfig } from './PlayerControlsLayout'

class SettingUtil {
  public backgroundImageSrc: string = ''
  public backgroundBlurImageSrc: string = ''
  public backgroundDropBlur: number = 0
  public backgroundColorMode: BackgroundColorMode = BackgroundColorMode.AUTO
  public enableBackgroundDarkImage: boolean = false
  public lyricTheme: number = 0
  public estimateLrcWords: boolean = false
  public allowBackgroundPlay: boolean = true
  public autoListenVideo: boolean = true
  public allowConcurrentPlay: boolean = false
  public autoActivePip: boolean = false
  public autoResumeOnReturn: boolean = false
  public allowPlayBackExist: boolean = false
  public fastForwardSeconds: string = '15'
  public smartGestureEnabled: boolean = false
  public knockShareEnabled: boolean = false
  public gripPostureEnabled: boolean = true
  public recentPlay: boolean = true
  public showToast: boolean = true
  public playerControlsLayout: PlayerControlsLayoutConfig = { version: PLAYER_CONTROLS_LAYOUT_VERSION }
  public defaultPlayerEngine: string = '系统播放器'
  public shortVideoMode: boolean = false
  public subtitleSize: string = '22'
  public subtitlePosition: number = 90
  public subtitlePreferredLanguage: SubtitlePreferredLanguage = SubtitlePreferredLanguage.SIMPLIFIED_CHINESE
  public subtitleColor: string = '#F0F0F0'
  public subtitleBold: boolean = false
  public subtitleItalic: boolean = false
  public subtitleBorderSize: number = 1
  public subtitleBorderColor: string = '#000000'
  public subtitleShadowEnabled: boolean = true
  public subtitleShadowSize: number = 6
  public subtitleShadowColor: string = '#000000'
  public subtitleBackgroundOpacity: number = 0
  public aiSubtitleSourceLanguage: string = 'zh'
  public aiSubtitleTargetLanguage: string = 'zh'
  public aiSubtitleFontSize: number = 2
  public aiSubtitleFontColor: string = '#FFFFFFFF'
  public aiSubtitleBackgroundOpacity: number = 50
  public allowDoubleFastForward: boolean = true
  public skipIntroTime: string = '0'
  public skipOutroTime: string = '0'
  public listDisplayMode: ListDisplayMode = ListDisplayMode.LIST_DISPLAY
  public randomCover: boolean = false
  public coverLayout: CoverLayoutMode = CoverLayoutMode.VERTICAL_PLATE
  public mpvDecodingMethod: MpvDecodingMethod = MpvDecodingMethod.HARDWARE_SURFACE
  public mpvGpuApi: MpvGpuApi = MpvGpuApi.OPENGL
  public mpvSdrToHdr: boolean = false
  public mpvAutoDeinterlace: boolean = false
  public mpvAudioPassthrough: boolean = false
  public mpvUsbExclusive: boolean = false
  public mpvUsbDsdMode: number = 0
  public mpvUsbDevice: string = ''
  public mpvUsbVolumeMode: number = 0
  public mpvShaderMode: number = 0
  public superResolutionState: boolean = false
  public smartRotation: boolean = true
  public longPressSpeed: number = 3
  public showSettingPageEntry: boolean = true
  public allowGestureEntry: boolean = true
  public showFrameImgStatus: boolean = true
  public exactSeek: boolean = true
  public danmakuHeatmapEnabled: boolean = true
  public jumpToHistoryTimeStatus: boolean = true
  public enableAiPrivacyAntiPeep: boolean = false
  public defaultBrightness: number = 0
  public listItemBackgroundBlur: boolean = false
  public maxListLine: number = 5
  public defaultDensityEnabled: boolean = true
  public seekSensitivity: number = 0
}

class SafeHeightUtil {
  public topSafeHeight: number = 0
  public bottomSafeHeight: number = 0
  public titleButtonInset: number = 0
  public lightTitleButtons: boolean = false

  public updateTopSafeHeight(windowTopInset: number): void {
    // 公共导航已为三键留出空间，页面只补足剩余的顶部安全区。
    this.topSafeHeight = Math.max(0, windowTopInset - this.titleButtonInset)
  }
}

@ObservedV2
export class PrivacySecureUtil {
  @Trace public isPrivacyBackground: boolean = false
  @Trace public receivedFilesVersion: number = 0
}

class PcUtil {
  public pcMode: boolean = false
}

export const SafeHeight: SafeHeightUtil = UIUtils.makeObserved(new SafeHeightUtil())

export const Setting = UIUtils.makeObserved(new SettingUtil())

export const Privacy = new PrivacySecureUtil()

export const Pc = UIUtils.makeObserved(new PcUtil())
