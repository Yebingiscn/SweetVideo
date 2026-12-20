import StreamHeaders from '../utils/StreamHeaders'
import FolderHierarchy from '../utils/FolderHierarchy'
import { FileFolder } from '../interfaces/FileFolderInterface'
import { VideoMetadata } from '../interfaces/VideoMetadataInterface'
import { VideoFormData } from '../forms/VideoFormData'
import { AudioEffectConfig } from '../interfaces/AudioEffectInterface'

import PreferencesUtil from './PreferencesUtil'
import { Context } from '@kit.AbilityKit'
import { SweetRepeatMode, normalizeRepeatMode } from '../common/enum/SweetRepeatMode'
import { BackgroundColorMode } from '../common/enum/BackgroundColorMode'
import { CoverLayoutMode, ListDisplayMode } from '../common/enum/DisplayMode'
import { MpvDecodingMethod, MpvGpuApi } from '../controller/MpvController/MpvTypes'
import { IPTVSource } from '../interfaces/IPTVInterface'
import { fileIo as fs } from '@kit.CoreFileKit'
import { PathUtils } from '../utils/PathUtils'
import { salmonLogger } from 'salmonlogger'
import { util } from '@kit.ArkTS'
import { SubtitlePreferredLanguage } from '../common/enum/SubtitleLanguage'
import { PrivacyAuthMode } from '../common/enum/PrivacyAuthMode'
import PrivacyFolderUtil, { PrivacyFolderState } from '../utils/PrivacyFolderUtil'
import AICaptionSettings, { AICaptionSettingsValue } from '../utils/AICaptionSettings'
import lazy ToolsUtil from '../utils/ToolsUtil'
import {
  decodePlayerControlsLayout,
  normalizePlayerControlsLayout,
  PlayerControlsLayoutConfig
} from '../utils/PlayerControlsLayout'

const DATA_BASE_NAME = 'sweet_video'
const AUDIO_EFFECT_CONFIG_KEY = 'audio_effect_config'
const PLAYER_CONTROLS_LAYOUT_KEY = 'player_controls_layout'
const PRIVACY_AUTH_MODE_KEY = 'privacyAuthMode'
const MAX_PREFERENCES_STRING_BYTES = 16 * 1024 * 1024

export default class Preferences {
  private static recentPlayChangeListeners: Set<() => void> = new Set()

  static subscribeRecentPlayChanges(listener: () => void): () => void {
    Preferences.recentPlayChangeListeners.add(listener)
    return () => {
      Preferences.recentPlayChangeListeners.delete(listener)
    }
  }

  private static notifyRecentPlayChanged(): void {
    // 通知只表示写入成功；页面自行读取最新值，不传递可能过期的对象快照。
    Array.from(Preferences.recentPlayChangeListeners).forEach(listener => {
      if (!Preferences.recentPlayChangeListeners.has(listener)) return
      try {
        listener()
      } catch (_error) {
        // 展示刷新失败不能把已经成功写入的历史记录判为保存失败。
        salmonLogger.addLog('Preferences', '刷新播放历史界面失败', true)
      }
    })
  }

  static getPlayerControlsLayout(context: Context): PlayerControlsLayoutConfig {
    try {
      const value = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, PLAYER_CONTROLS_LAYOUT_KEY, '', true)
      return decodePlayerControlsLayout(typeof value === 'string' ? value : '')
    } catch (_) {
      return normalizePlayerControlsLayout()
    }
  }

  static async savePlayerControlsLayout(context: Context, value: PlayerControlsLayoutConfig): Promise<void> {
    const previous = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, PLAYER_CONTROLS_LAYOUT_KEY, '', true)
    const encoded = JSON.stringify(normalizePlayerControlsLayout(value))
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, PLAYER_CONTROLS_LAYOUT_KEY, encoded, true)
    try {
      await PreferencesUtil.flushPending(context, DATA_BASE_NAME)
    } catch (_) {
      const current = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, PLAYER_CONTROLS_LAYOUT_KEY, '', true)
      if (current === encoded) {
        PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, PLAYER_CONTROLS_LAYOUT_KEY, previous, true)
      }
      throw new Error('Player controls layout could not be saved')
    }
  }

  static getHiCarLayout(context: Context): boolean {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'hicar_layout', false) as boolean
  }

  static saveHiCarLayout(context: Context, enabled: boolean): void {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'hicar_layout', enabled)
  }

  private static fileFolderCache: FileFolder[] | null = null
  private static videoDateToFolderDate: Map<string, string> | null = null
  private static videoUriSet: Set<string> | null = null

  static invalidateFileFolderCache() {
    Preferences.fileFolderCache = null
    Preferences.videoDateToFolderDate = null
    Preferences.videoUriSet = null
  }

  static findVideoByDate(context: Context, videoDate: string, requireSuccess: boolean = false):
    [VideoMetadata | undefined, VideoMetadata[], string | undefined] {
    const folders = Preferences.getFileFolder(context, requireSuccess)
    if (Preferences.fileFolderCache === null) return [undefined, [], undefined]
    if (!Preferences.videoDateToFolderDate) {
      Preferences.buildVideoDateIndex(folders)
    }
    const folderDate = Preferences.videoDateToFolderDate!.get(videoDate)
    if (folderDate) {
      const folder = folders.find(f => f.date === folderDate)
      if (folder) {
        return [folder.video_list.find(v => v.date === videoDate), folder.video_list, folderDate]
      }
    }
    return [undefined, [], undefined]
  }

  static getVideoUriSet(context: Context): Set<string> {
    if (Preferences.videoUriSet !== null) {
      return Preferences.videoUriSet!
    }
    const folders = Preferences.getFileFolder(context)
    if (Preferences.fileFolderCache === null) return new Set<string>()
    Preferences.buildVideoUriSet(folders)
    return Preferences.videoUriSet!
  }

  static saveMpvDecodingMethod(context: Context, decodingMethod: MpvDecodingMethod) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'mpv_decoding_method', decodingMethod)
  }

  static saveMpvGpuApi(context: Context, gpuApi: MpvGpuApi) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'mpv_gpu_api', gpuApi)
  }

  static saveMpvSdrToHdr(context: Context, enabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'mpv_sdr_to_hdr', enabled)
  }

  static saveMpvAutoDeinterlace(context: Context, enabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'mpv_auto_deinterlace', enabled)
  }

  static saveMpvAudioPassthrough(context: Context, enabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'mpv_audio_passthrough', enabled)
  }

  static saveMpvUsb(context: Context, enabled: boolean, dsdMode: number, device: string, volumeMode: number = 0) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'mpv_usb_volume_mode', volumeMode)
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'mpv_usb_exclusive', enabled)
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'mpv_usb_dsd_mode', dsdMode)
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'mpv_usb_device', device)
  }

  // 首页视频数据
  static getVideoMetaData(context: Context) {
    return Preferences.getFileFolder(context)[0]?.video_list ?? [] as VideoMetadata[]
  }

  // 隐私空间视频数据
  static getVideoMetaDataEncryption(context: Context, requireSuccess: boolean = false) {
    const videos = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'video_meta_data_encryption',
      [], requireSuccess) as VideoMetadata[]
    videos.forEach(video => Preferences.normalizePlayableResolution(video))
    return videos
  }

  static getPrivacyFolders(context: Context): PrivacyFolderState {
    const value = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'privacy_folder_state', '', true) as string
    return PrivacyFolderUtil.parse(value)
  }

  static savePrivacyFolders(context: Context, state: PrivacyFolderState): void {
    // 一次写入目录和归属；写入异常必须上抛，不能用空目录覆盖已有数据。
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'privacy_folder_state',
      JSON.stringify(PrivacyFolderUtil.copy(state)), true)
  }

  // 所有文件夹视频数据
  static getFileFolder(context: Context, requireSuccess: boolean = false): FileFolder[] {
    if (Preferences.fileFolderCache !== null) {
      return Preferences.fileFolderCache!
    }
    let folders: FileFolder[]
    try {
      folders = Preferences.getSavedFileFolders(context)
    } catch (_error) {
      // 仅展示允许回退，不能把读取失败的空列表发布为库或索引。
      if (requireSuccess) throw new Error('Media library could not be read')
      salmonLogger.addLog('Preferences', '读取视频库失败，未初始化缓存', true)
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.library_operation_failed').id))
      return []
    }
    folders.forEach(f => {
      if (f.parent_date == undefined) {
        f.parent_date = null
      }
      f.video_list.forEach(video => Preferences.normalizePlayableResolution(video))
    })
    const repaired = FolderHierarchy.repair(folders)
    if (repaired.some((folder, index) => folder.date !== folders[index].date ||
      folder.parent_date !== folders[index].parent_date)) {
      // 首次修复前保留原始数据，避免覆盖历史备份。
      try {
        const pref = PreferencesUtil.getPreferencesInstance(context, DATA_BASE_NAME)
        if (!pref.hasSync('file_folder_before_hierarchy_repair')) {
          pref.putSync('file_folder_before_hierarchy_repair', folders)
        }
        PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'file_folder', repaired, true)
      } catch (error) {
        // 备份失败时不覆盖持久数据；本次仍使用修复后的内存视图。
        salmonLogger.addLog('Preferences', '文件夹修复备份失败，code=' + error.code, true)
      }
      salmonLogger.addLog('Preferences', '已修复文件夹标识或层级，全部条目保留')
    }
    // 读取持久化数据必须保持轻量：排序属于展示层，不能阻塞启动首帧。
    // 仍保持首页在首位，兼容依赖 folders[0] 的既有调用方。
    const homeFolder = repaired.find(f => f.name === '首页' && f.parent_date === null)
    const result = homeFolder ? [homeFolder, ...repaired.filter(f => f.date !== homeFolder.date)] : repaired
    Preferences.fileFolderCache = result
    return result
  }

  static getFileFolderForUpdate(context: Context): FileFolder[] {
    return Preferences.deepCopyFileFolders(Preferences.getFileFolder(context, true))
  }

  // 清理只读取存储快照，不使用或替换界面缓存。
  static getSavedFileFolders(context: Context): FileFolder[] {
    const folders = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'file_folder', [], true) as FileFolder[]
    if (!Array.isArray(folders) || folders.some(folder => !folder || !Array.isArray(folder.video_list))) {
      throw new Error('Invalid media library data')
    }
    return folders
  }

  static getSavedVideoDates(context: Context, privateMode: boolean): Set<string> {
    const dates: Set<string> = new Set()
    if (privateMode) {
      Preferences.getVideoMetaDataEncryption(context, true).forEach(video => dates.add(video.date))
    } else {
      const folders = Preferences.getSavedFileFolders(context)
      folders.forEach(folder => folder.video_list.forEach(video => dates.add(video.date)))
    }
    return dates
  }

  // 最近播放视频数据
  static getRecentPlay(context: Context, requireSuccess: boolean = false) {
    const videos = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'recent_play', [], requireSuccess) as VideoMetadata[]
    videos.forEach(video => Preferences.normalizePlayableResolution(video))
    return videos
  }

  static getPassword(context: Context) {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'passwd', '') as string
  }

  static getDefaultPlayerEngine(context: Context) {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, "defaultPlayerEngine", '系统播放器') as string
  }

  static getVideoSpeed(context: Context) {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'video_speed', '1x') as string
  }

  static getLoudnessGain(context: Context): number {
    const gain = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'loudness_gain', 0)
    return typeof gain === 'number' && Number.isFinite(gain) ? Math.max(-90, Math.min(24, gain)) : 0
  }

  static saveLoudnessGain(context: Context, gain: number): void {
    if (!Number.isFinite(gain)) return
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'loudness_gain', Math.max(-90, Math.min(24, gain)))
  }

  static getAudioEffectConfig(context: Context): AudioEffectConfig {
    const value = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, AUDIO_EFFECT_CONFIG_KEY, '')
    return typeof value === 'string' ? AudioEffectConfig.fromStored(value) : new AudioEffectConfig()
  }

  static saveAudioEffectConfig(context: Context, config: AudioEffectConfig): void {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, AUDIO_EFFECT_CONFIG_KEY, JSON.stringify(config))
  }

  static getRepeatModeState(context: Context): SweetRepeatMode {
    const storedMode = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'repeatMode',
      SweetRepeatMode.LIST) as SweetRepeatMode
    const repeatMode = normalizeRepeatMode(storedMode)
    if (storedMode !== repeatMode) {
      PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'repeatMode', repeatMode)
      salmonLogger.addLog('Preferences', '已将旧的或无效播放模式恢复为列表循环', false)
    }
    return repeatMode
  }

  static getBackgroundColorMode(context: Context) {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'backgroundColorMode',
      BackgroundColorMode.AUTO) as BackgroundColorMode
  }

  static saveRandomCover(context: Context, enabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'randomCover', enabled)
  }

  static saveCoverLayoutMode(context: Context, coverLayoutMode: CoverLayoutMode) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'coverLayoutMode', coverLayoutMode)
  }

  static saveBackgroundColorMode(context: Context, backgroundColorMode: BackgroundColorMode) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'backgroundColorMode', backgroundColorMode)
  }

  static saveShowSettingPageEntry(context: Context, showSettingPageEntry: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'showSettingPageEntry', showSettingPageEntry)
  }

  static saveAllowGestureEntry(context: Context, allowGestureEntry: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'allowGestureEntry', allowGestureEntry)
  }

  static saveSkipIntroTime(context: Context, skipIntroTime: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'skipIntroTime', skipIntroTime)
  }

  static saveSkipOutroTime(context: Context, skipOutroTime: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'skipOutroTime', skipOutroTime)
  }

  static saveVideoSpeed(context: Context, video_speed: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'video_speed', video_speed)
  }

  static saveRepeatModeState(context: Context, repeatMode: SweetRepeatMode) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'repeatMode', normalizeRepeatMode(repeatMode))
  }

  static saveDefaultPlayerEngine(context: Context, defaultPlayerEngine: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "defaultPlayerEngine", defaultPlayerEngine)
  }

  static saveShortVideoMode(context: Context, enabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'shortVideoMode', enabled)
  }

  static saveSubtitleSize(context: Context, subtitleSize: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "subtitleSize", subtitleSize)
  }

  static saveSubtitlePosition(context: Context, value: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'subtitlePosition', value)
  }

  static saveSubtitlePreferredLanguage(context: Context, value: SubtitlePreferredLanguage) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'subtitlePreferredLanguage', value)
  }

  static saveSubtitleColor(context: Context, value: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'subtitleColor', value)
  }

  static saveSubtitleBold(context: Context, value: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'subtitleBold', value)
  }

  static saveSubtitleItalic(context: Context, value: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'subtitleItalic', value)
  }

  static saveSubtitleBorderSize(context: Context, value: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'subtitleBorderSize', value)
  }

  static saveSubtitleBorderColor(context: Context, value: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'subtitleBorderColor', value)
  }

  static saveSubtitleShadowEnabled(context: Context, value: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'subtitleShadowEnabled', value)
  }

  static saveSubtitleShadowSize(context: Context, value: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'subtitleShadowSize', value)
  }

  static saveSubtitleShadowColor(context: Context, value: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'subtitleShadowColor', value)
  }

  static saveSubtitleBackgroundOpacity(context: Context, value: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'subtitleBackgroundOpacity', value)
  }

  static saveAISubtitleSettings(context: Context, value: AICaptionSettingsValue): void {
    const settings = AICaptionSettings.normalize(value)
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'aiSubtitleSourceLanguage', settings.sourceLanguage)
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'aiSubtitleTargetLanguage', settings.targetLanguage)
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'aiSubtitleFontSize', settings.fontSize)
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'aiSubtitleFontColor', settings.fontColor)
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'aiSubtitleBackgroundOpacity', settings.backgroundOpacity)
  }

  static saveFastForwardSeconds(context: Context, fastForwardSeconds: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "fastForwardSeconds", fastForwardSeconds)
  }

  static saveSmartGestureEnabled(context: Context, enabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'smartGestureEnabled', enabled)
  }

  static saveKnockShareEnabled(context: Context, enabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'knockShareEnabled', enabled)
  }

  static saveGripPostureEnabled(context: Context, enabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'gripPostureEnabled', enabled)
  }

  static saveAllowDoubleFastForwardState(context: Context, isEnabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "allowDoubleFastForward", isEnabled)
  }

  static saveAllowPlayBackExistState(context: Context, isEnabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "allowPlayBackExist", isEnabled)
  }

  static saveAutoListenVideo(context: Context, enabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "autoListenVideo", enabled)
  }

  static saveEstimateLrcWords(context: Context, enabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "estimateLrcWords", enabled)
  }

  static saveLyricTheme(context: Context, theme: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "lyricTheme", theme)
  }

  static saveAllowBackgroundPlayState(context: Context, isEnabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "allowBackgroundPlay", isEnabled)
  }

  static saveAllowConcurrentPlayState(context: Context, isEnabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "allowConcurrentPlay", isEnabled)
  }

  static saveAutoActivePip(context: Context, isEnabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "autoActivePip", isEnabled)
  }

  static saveAutoResumeOnReturn(context: Context, isEnabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "autoResumeOnReturn", isEnabled)
  }

  static getAutoResumeOnReturn(context: Context) {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, "autoResumeOnReturn", false) as boolean
  }

  static saveRecentPlayState(context: Context, isEnabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "recentPlay", isEnabled)
  }

  static saveShowToast(context: Context, isEnabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "showToast", isEnabled)
  }

  static savePassword(context: Context, password: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'passwd', password)
  }

  static getPrivacyAuthMode(context: Context): PrivacyAuthMode {
    const mode = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, PRIVACY_AUTH_MODE_KEY,
      PrivacyAuthMode.FACE)
    return mode === PrivacyAuthMode.FINGERPRINT || mode === PrivacyAuthMode.PASSWORD ? mode : PrivacyAuthMode.FACE
  }

  static savePrivacyAuthMode(context: Context, mode: PrivacyAuthMode): void {
    const pref = PreferencesUtil.getPreferencesInstance(context, DATA_BASE_NAME)
    const previousMode = pref.getSync(PRIVACY_AUTH_MODE_KEY, PrivacyAuthMode.FACE)
    pref.putSync(PRIVACY_AUTH_MODE_KEY, mode)
    try {
      pref.flushSync()
    } catch (_) {
      pref.putSync(PRIVACY_AUTH_MODE_KEY, previousMode)
      throw new Error('Privacy authentication mode could not be saved')
    }
  }

  static saveOOBEVersion(context: Context, OOBEVersion: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "OOBEVersion", OOBEVersion)
  }

  static saveSmartRotation(context: Context, smartRotationState: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, "smartRotation", smartRotationState)
  }

  //保存首页 TODO 这里需要施工
  static saveVideoMetaData(context: Context, video_meta_data: VideoMetadata[]) {
    const folders = Preferences.getFileFolder(context)
    const rootFolderIndex: number = folders.findIndex(i => i.name === '首页')
    if (rootFolderIndex !== -1) {
      folders[rootFolderIndex].video_list = video_meta_data
      Preferences.saveFileFolder(context, folders)
    }
  }

  static saveVideoMetaDataEncryption(context: Context, video_meta_data_encryption: VideoMetadata[],
    requireSuccess: boolean = false) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'video_meta_data_encryption',
      video_meta_data_encryption, requireSuccess)
  }

  // 保存所有文件夹视频数据
  static saveFileFolder(context: Context, file_folder: FileFolder[], requireSuccess: boolean = false) {
    const copied = FolderHierarchy.repair(Preferences.deepCopyFileFolders(file_folder))
    try {
      PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'file_folder', copied, true)
    } catch (_error) {
      if (requireSuccess) throw new Error('Media library could not be saved')
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.library_operation_failed').id))
      return
    }
    Preferences.fileFolderCache = copied
    Preferences.buildVideoDateIndex(copied)
    Preferences.buildVideoUriSet(copied)
  }

  static appendImportedVideos(context: Context, additions: Map<string, VideoMetadata[]>): number {
    const folders = Preferences.getFileFolder(context, true)
    const uriSet = Preferences.getVideoUriSet(context)
    if (!Preferences.videoDateToFolderDate) Preferences.buildVideoDateIndex(folders)
    const byDate = new Map<string, FileFolder>()
    folders.forEach(folder => byDate.set(folder.date, folder))
    const replacements = new Map<string, FileFolder>()
    const accepted: VideoMetadata[] = []
    const acceptedFolders = new Map<string, string>()
    const acceptedUris = new Set<string>()
    for (const entry of additions) {
      const folder = byDate.get(entry[0])
      if (!folder) throw new Error('Import target folder no longer exists')
      const videos = entry[1].filter(video => {
        if (uriSet.has(video.uri) || acceptedUris.has(video.uri)) return false
        acceptedUris.add(video.uri)
        return true
      })
      if (videos.length === 0) continue
      const newVideos = Preferences.deepCopyFileFolders([
        { name: folder.name, date: folder.date, parent_date: folder.parent_date, video_list: videos }
      ])[0].video_list
      accepted.push(...newVideos)
      newVideos.forEach(video => acceptedFolders.set(video.date, folder.date))
      replacements.set(folder.date, {
        name: folder.name, date: folder.date, parent_date: folder.parent_date,
        video_list: [...folder.video_list, ...newVideos]
      })
    }
    if (accepted.length === 0) return 0
    const updated = folders.map(folder => replacements.get(folder.date) ?? folder)
    // putSync 成功后才发布缓存和增量索引，失败时不让内存伪装成已保存。
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'file_folder', updated, true)
    Preferences.fileFolderCache = updated
    acceptedFolders.forEach((folderDate, videoDate) => Preferences.videoDateToFolderDate!.set(videoDate, folderDate))
    accepted.forEach(video => uriSet.add(video.uri))
    return accepted.length
  }

  static copyPlaybackMetadata(video: VideoMetadata): VideoMetadata {
    return Preferences.deepCopyFileFolders([
      { name: '', date: '', parent_date: null, video_list: [video] }
    ])[0].video_list[0]
  }

  static savePlaybackMetadata(context: Context, videoDate: string,
    update?: (video: VideoMetadata) => void): VideoMetadata {
    const found = Preferences.findVideoByDate(context, videoDate)
    if (!found[0] || !found[2]) throw new Error('Video metadata no longer exists')
    const video = found[0]
    const copied = Preferences.copyPlaybackMetadata(video)
    update?.(copied)
    const updated = Preferences.getFileFolder(context).map((folder: FileFolder): FileFolder => {
      if (folder.date !== found[2]) return folder
      return {
        name: folder.name, date: folder.date, parent_date: folder.parent_date,
        video_list: folder.video_list.map(item => item.date === videoDate ? copied : item)
      }
    })
    // 播放设置不改变 URI、标识或层级，无需修复全库及重建检索索引。
    // 先写成功再发布新对象；失败时不能让缓存伪装成已经保存。
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'file_folder', updated, true)
    Preferences.fileFolderCache = updated
    return copied
  }

  static flushPending(context: Context): Promise<void> {
    return PreferencesUtil.flushPending(context, DATA_BASE_NAME)
  }

  static saveRecentPlay(context: Context, recent_play_deque: VideoMetadata[], requireSuccess: boolean = false) {
    try {
      PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'recent_play', recent_play_deque, true)
    } catch (_error) {
      if (requireSuccess) throw new Error('Playback history could not be saved')
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.library_operation_failed').id))
      return
    }
    // 桌面卡片是派生数据，刷新失败不能把已成功写入的历史判为失败。
    try {
      VideoFormData.save(context, recent_play_deque)
    } catch (_error) {
      salmonLogger.addLog('Preferences', '更新播放历史卡片失败', true)
    }
    Preferences.notifyRecentPlayChanged()
  }

  static saveEnableBackgroundDarkImage(context: Context, enableBackgroundDarkImage: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'enableBackgroundDarkImage', enableBackgroundDarkImage)
  }

  static saveListItemBackgroundBlur(context: Context, listItemBackgroundBlur: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'listItemBackgroundBlur', listItemBackgroundBlur)
  }

  static saveSeekSensitivity(context: Context, seekSensitivity: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'seekSensitivity', seekSensitivity)
  }

  static saveListDisplayMode(context: Context, listDisplayMode: ListDisplayMode) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'listDisplayMode', listDisplayMode)
  }

  static saveLongPressSpeed(context: Context, longPressSpeed: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'longPressSpeed', longPressSpeed)
  }

  static saveBackgroundDropBlur(context: Context, backgroundDropBlur: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'backgroundDropBlur', backgroundDropBlur)
  }

  static saveShowFrameTime(context: Context, showFrameTime: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'showFrameTime', showFrameTime)
  }

  static saveExactSeek(context: Context, enabled: boolean): void {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'exactSeek', enabled)
  }

  static saveDanmakuHeatmapEnabled(context: Context, enabled: boolean): void {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'danmakuHeatmapEnabled', enabled)
  }

  static saveJumpToHistoryTime(context: Context, jumpToHistoryTime: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'jumpToHistoryTime', jumpToHistoryTime)
  }

  static saveSuperResolutionState(context: Context, superResolutionState: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'superResolutionState', superResolutionState)
  }

  static saveMpvShaderMode(context: Context, mpvShaderMode: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'mpvShaderMode', mpvShaderMode)
  }

  static getSortField(context: Context): string {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'sortField', '') as string
  }

  static saveSortField(context: Context, sortField: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'sortField', sortField)
  }

  static getSortAsc(context: Context): boolean {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'sortAsc', true) as boolean
  }

  static saveSortAsc(context: Context, sortAsc: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'sortAsc', sortAsc)
  }

  static getFolderSortField(context: Context): string {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'folderSortField', '') as string
  }

  static getDirectoryView(context: Context): boolean {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'home_directory_view', false) as boolean
  }

  static saveDirectoryView(context: Context, enabled: boolean): void {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'home_directory_view', enabled)
  }

  static saveFolderSortField(context: Context, sortField: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'folderSortField', sortField)
    Preferences.invalidateFileFolderCache()
  }

  static getFolderSortAsc(context: Context): boolean {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'folderSortAsc', true) as boolean
  }

  static saveFolderSortAsc(context: Context, sortAsc: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'folderSortAsc', sortAsc)
    Preferences.invalidateFileFolderCache()
  }

  static getPinyinSort(context: Context): boolean {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'pinyinSort', true) as boolean
  }

  static savePinyinSort(context: Context, pinyinSort: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'pinyinSort', pinyinSort)
    Preferences.invalidateFileFolderCache()
  }

  static getUserIsLogin(context: Context): boolean {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'userIsLogin', false) as boolean
  }

  static saveUserIsLogin(context: Context, isLogin: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'userIsLogin', isLogin)
  }

  static getUserAvatar(context: Context): string {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'userAvatar', '') as string
  }

  static saveUserAvatar(context: Context, userAvatar: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'userAvatar', userAvatar, true)
  }

  static getUserNickName(context: Context): string {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'userNickName', '') as string
  }

  static saveUserNickName(context: Context, nickName: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'userNickName', nickName)
  }

  static getUserAuthorizationCode(context: Context): string {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'userAuthorizationCode', '') as string
  }

  static saveUserAuthorizationCode(context: Context, authorizationCode: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'userAuthorizationCode', authorizationCode)
  }

  static getUserUnionID(context: Context): string {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'userUnionID', '') as string
  }

  static saveUserUnionID(context: Context, unionID: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'userUnionID', unionID)
  }

  static getUserOpenID(context: Context): string {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'userOpenID', '') as string
  }

  static saveUserOpenID(context: Context, openID: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'userOpenID', openID)
  }

  static getUserIdToken(context: Context): string {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'userIdToken', '') as string
  }

  static saveUserIdToken(context: Context, idToken: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'userIdToken', idToken)
  }

  static saveScreenExtend(context: Context, screenExtend: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'screenExtend', screenExtend)
  }

  static getScreenExtend(context: Context): string {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'screenExtend', '原始比例') as string
  }

  static saveEnableAiPrivacyAntiPeep(context: Context, enableAiPrivacyAntiPeep: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'enableAiPrivacyAntiPeep', enableAiPrivacyAntiPeep)
  }

  static saveUserIsVip(context: Context, isVip: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'userIsVip', isVip)
  }

  static getUserIsVip(context: Context): boolean {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'userIsVip', false) as boolean
  }

  static saveDefaultBrightness(context: Context, defaultBrightness: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'defaultBrightness', defaultBrightness)
  }

  static saveDefaultDensityEnabled(context: Context, defaultDensityEnabled: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'defaultDensityEnabled', defaultDensityEnabled)
  }

  static getDefaultDensityEnabled(context: Context): boolean {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'defaultDensityEnabled', true) as boolean
  }

  static saveCollapsedFolderDates(context: Context, dates: string[]) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'collapsedFolderDates', dates)
  }

  static getCollapsedFolderDates(context: Context): string[] {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'collapsedFolderDates', []) as string[]
  }

  static saveEmbedSidebarVisible(context: Context, visible: boolean) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'embedSidebarVisible', visible)
  }

  static getEmbedSidebarVisible(context: Context): boolean {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'embedSidebarVisible', true) as boolean
  }

  static saveDefaultStartupFolder(context: Context, folderDate: string) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'defaultStartupFolder', folderDate)
  }

  static getDefaultStartupFolder(context: Context): string {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'defaultStartupFolder', '') as string
  }

  static saveMaxListLine(context: Context, maxListLine: number) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'maxListLine', maxListLine)
  }

  static getNetworkStreams(context: Context, requireSuccess: boolean = false): VideoMetadata[] {
    const streams = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'network_streams', [],
      requireSuccess) as VideoMetadata[]
    if (requireSuccess && !Array.isArray(streams)) throw new Error('Invalid network stream data')
    return streams
  }

  static saveNetworkStreams(context: Context, streams: VideoMetadata[], requireSuccess: boolean = false) {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'network_streams', streams, requireSuccess)
  }

  static getLastIPTVChannelKey(context: Context): string {
    return PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'iptv_last_channel_key', '', true) as string
  }

  static saveLastIPTVChannelKey(context: Context, key: string): void {
    PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'iptv_last_channel_key', key, true)
  }

  static getIPTVSources(context: Context): IPTVSource[] {
    try {
      const path = Preferences.getIPTVCachePath()
      if (path && fs.accessSync(path)) {
        return JSON.parse(fs.readTextSync(path)) as IPTVSource[]
      }
      const value = PreferencesUtil.getPreferencesValue(context, DATA_BASE_NAME, 'iptv_sources', '[]') as string
      return JSON.parse(value) as IPTVSource[]
    } catch (error) {
      salmonLogger.addLog('Preferences', `read IPTV sources failed: ${String(error)}`, true)
      return []
    }
  }

  static saveIPTVSources(context: Context, sources: IPTVSource[]) {
    try {
      const path = Preferences.getIPTVCachePath()
      if (!path) {
        return
      }
      const tempPath = `${path}.tmp`
      const file = fs.openSync(tempPath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC)
      fs.writeSync(file.fd, JSON.stringify(sources), { encoding: 'utf-8' })
      fs.closeSync(file)
      if (fs.accessSync(path)) {
        fs.unlinkSync(path)
      }
      fs.renameSync(tempPath, path)
      const summaries = sources.map(source => ({
        id: source.id,
        name: source.name,
        sourceType: source.sourceType,
        location: source.location,
        userAgent: source.userAgent,
        headers: source.headers,
        epgUrl: source.epgUrl,
        channels: [],
        channelCount: source.channelCount,
        groupCount: source.groupCount,
        createdTime: source.createdTime,
        updatedTime: source.updatedTime,
        lastRefreshTime: source.lastRefreshTime,
        lastEpgRefreshTime: source.lastEpgRefreshTime,
        lastRefreshStatus: source.lastRefreshStatus,
        lastError: source.lastError,
        epgMatchedCount: source.epgMatchedCount
      } as IPTVSource))
      const summaryText = JSON.stringify(summaries)
      const summaryBytes = new util.TextEncoder().encodeInto(summaryText).byteLength
      if (summaryBytes <= MAX_PREFERENCES_STRING_BYTES) {
        PreferencesUtil.putPreferencesValue(context, DATA_BASE_NAME, 'iptv_sources', summaryText)
      } else {
        PreferencesUtil.delPreferencesValue(context, DATA_BASE_NAME, 'iptv_sources')
      }
    } catch (error) {
      salmonLogger.addLog('Preferences', `save IPTV sources failed: ${String(error)}`, true)
    }
  }

  private static getIPTVCachePath(): string {
    return PathUtils.sandboxPath ? `${PathUtils.sandboxPath}/iptv_sources.json` : ''
  }

  private static deepCopyFileFolders(source: FileFolder[]): FileFolder[] {
    const result: FileFolder[] = []
    for (const folder of source) {
      const copiedVideos: VideoMetadata[] = []
      for (const v of folder.video_list) {
        const copiedVideo: VideoMetadata = {
          uri: v.uri,
          network_custom_headers: v.network_custom_headers ? StreamHeaders.merge(v.network_custom_headers) : undefined,
          network_user_agent: v.network_user_agent,
          title: v.title,
          artist: v.artist,
          album: v.album,
          date: v.date,
          size: Preferences.resolvePlayableResolution(v),
          cover_size: v.cover_size ? v.cover_size.slice() : undefined,
          has_video_track: v.has_video_track,
          time: v.time,
          last_play: v.last_play,
          bluray_title_id: v.bluray_title_id,
          last_played_at: v.last_played_at,
          format: v.format,
          video_size: v.video_size,
          bit_rate: v.bit_rate,
          hdr_type: v.hdr_type,
          audio_type: v.audio_type,
          frame_rate: v.frame_rate,
          start_time: v.start_time,
          end_time: v.end_time,
          end_time_is_duration: v.end_time_is_duration,
          external_subtitle_format: v.external_subtitle_format,
          pointA: v.pointA,
          pointB: v.pointB,
          subtitle_mode: v.subtitle_mode,
          subtitle_visible: v.subtitle_visible,
          subtitle_ai_asr_shown: v.subtitle_ai_asr_shown,
          subtitle_3d_mode: v.subtitle_3d_mode,
          subtitle_offset_millis: v.subtitle_offset_millis,
          subtitle_track_id: v.subtitle_track_id,
          audio_track_id: v.audio_track_id,
          audio_track_delays: v.audio_track_delays?.slice(),
          external_audio_file: v.external_audio_file,
          external_audio_name: v.external_audio_name,
          external_audio_selected: v.external_audio_selected,
          external_audio_offset_ms: v.external_audio_offset_ms,
          smb_subtitle_uri: v.smb_subtitle_uri,
          webdav_subtitle_uri: v.webdav_subtitle_uri,
          ftp_subtitle_uri: v.ftp_subtitle_uri
        }
        copiedVideos.push(copiedVideo)
      }
      const copiedFolder: FileFolder = {
        name: folder.name,
        date: folder.date,
        video_list: copiedVideos,
        parent_date: folder.parent_date
      }
      result.push(copiedFolder)
    }
    return result
  }

  private static resolvePlayableResolution(video: VideoMetadata): number[] {
    if (video.size && video.size.length >= 2 && video.size[0] > 0 && video.size[1] > 0) {
      return video.size.slice()
    }
    if (video.cover_size && video.cover_size.length >= 2 &&
      video.cover_size[0] > 0 && video.cover_size[1] > 0) {
      return video.cover_size.slice()
    }
    return [1, 1]
  }

  private static normalizePlayableResolution(video: VideoMetadata): void {
    video.size = Preferences.resolvePlayableResolution(video)
  }

  private static buildVideoDateIndex(folders: FileFolder[]) {
    const map = new Map<string, string>()
    for (const folder of folders) {
      for (const video of folder.video_list) {
        map.set(video.date, folder.date)
      }
    }
    Preferences.videoDateToFolderDate = map
  }

  private static buildVideoUriSet(folders: FileFolder[]) {
    const set = new Set<string>()
    for (const folder of folders) {
      for (const video of folder.video_list) {
        set.add(video.uri)
      }
    }
    Preferences.videoUriSet = set
  }
}
