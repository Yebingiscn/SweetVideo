import BluRayDirectory from '../../utils/BluRayDirectory'
import IsoFileUtil from '../../utils/IsoFileUtil'
import ImageStorage from '../../utils/ImageStorage'
import { smbClose, SmbEntry } from 'libmpvnative.so'
import { fileIo as fs } from '@kit.CoreFileKit'
import { ListDisplayMode } from '../../common/enum/DisplayMode'
import { PathUtils } from '../../utils/PathUtils'
import FFmpegThumbnailUtil from '../../utils/FFmpegThumbnailUtil'
import { salmonLogger } from 'salmonlogger'
import { InfoConfirmDialog } from '../../component/Dialog/InfoConfirmDialog'
import { SmbServerDialog } from '../../component/Dialog/SmbServerDialog'
import { SmbServer } from '../../interfaces/SmbInterface'
import { VideoMetadata } from '../../interfaces/VideoMetadataInterface'
import { SafeHeight, Setting } from '../../utils/ObservedUtil'
import RecentPlayUtil from '../../utils/RecentPlayUtil'
import SmbUtil from '../../utils/SmbUtil'
import ToolsUtil from '../../utils/ToolsUtil'
import VideoInfoUtil from '../../utils/VideoInfoUtil'
import { HdsNavDestination, HideMode } from '@kit.UIDesignKit'
import { uiMaterial } from '@kit.ArkUI'
import { SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit'
import { MaterialCapability } from '../../common/MaterialCapability'
import {
  LIBRARY_CARD_RADIUS, LIBRARY_LIST_GAP, LIBRARY_PAGE_GUTTER, LibraryEmptyState, LibraryLoadingState,
  NetworkDirectoryBar, NetworkItemText, NetworkServerRow, libraryCardBackground, networkLibraryTitleBar
} from '../../component/common/LibraryPageComponents'

interface SmbEntryView {
  entry: SmbEntry
  list: boolean
}

@ComponentV2
export struct SmbPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack()
  @Local servers: SmbServer[] = []
  @Local server: SmbServer | undefined = undefined
  @Local entries: SmbEntry[] = []
  @Local folder: string = ''
  @Local discIndexPath: string | undefined = undefined
  @Local loading: boolean = false
  @Local error: string = ''
  @Local contentWidth: number = 360
  @Local directoryVersion: number = 0
  @Local covers: Record<string, string> = {}
  @Local coverRatios: Record<string, number> = {}
  private thumbnailVersion: number = 0
  private thumbnailRunning: boolean = false
  private thumbnailQueue: SmbEntry[] = []
  private thumbnailVisible: Set<string> = new Set()
  private thumbnailAttempted: Set<string> = new Set()
  private thumbnailUrl: string = ''
  private thumbnailActive: boolean = true
  private allEntries: SmbEntry[] = []
  private recentItems: Map<string, VideoMetadata> = new Map()
  private requestVersion: number = 0
  private pendingDelete: SmbServer | undefined = undefined
  private scroller: Scroller = new Scroller()
  private directoryScroller: Scroller = new Scroller()
  private dialog: CustomDialogController = new CustomDialogController({
    builder: SmbServerDialog({ onSaved: () => this.reloadServers() }),
    cornerRadius: 20,
    systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK
    }) : undefined,
    autoCancel: false
  })
  private deleteDialog: CustomDialogController = new CustomDialogController({
    builder: InfoConfirmDialog(
      { textInfo: $r('app.string.delete_smb_connection'), confirm: () => this.removeServer() }),
    cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK
    }) : undefined
  })

  aboutToAppear(): void {
    this.reloadServers()
  }

  aboutToDisappear(): void {
    this.requestVersion++
    this.stopThumbnails()
  }

  @Builder
  EntryCover($$: SmbEntryView) {
    Stack() {
      SymbolGlyph($$.entry.directory ? $r('sys.symbol.folder') : $r('sys.symbol.play_round_triangle'))
        .fontSize(32).fontColor([$r('app.color.main_color')])
      if (!$$.entry.directory && this.covers[$$.entry.name]) {
        Image(this.covers[$$.entry.name])
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .dynamicRangeMode(DynamicRangeMode.CONSTRAINT)
          .onComplete((event) => {
            if (event && event.width > 0 && event.height > 0) {
              const ratio = Math.max(0.6, Math.min(2.4, event.width / event.height))
              if (this.coverRatios[$$.entry.name] !== ratio) {
                const ratios: Record<string, number> = {}
                Object.keys(this.coverRatios).forEach((key: string) => {
                  ratios[key] = this.coverRatios[key]
                })
                ratios[$$.entry.name] = ratio
                this.coverRatios = ratios
              }
            }
          })
      }
    }
    .width($$.list ? 112 : '100%')
    .aspectRatio($$.list || Setting.listDisplayMode === ListDisplayMode.GRID_DISPLAY ? 16 / 9 :
      (this.coverRatios[$$.entry.name] ?? 16 / 9))
    .backgroundColor($r('app.color.list_item_background'))
    .borderRadius(LIBRARY_CARD_RADIUS)
    .clip(true)
  }

  @Builder
  EntryText($$: SmbEntryView) {
    NetworkItemText({
      title: $$.entry.name,
      detail: $$.entry.directory ? $r('app.string.folder') : ToolsUtil.formatFileSize($$.entry.size),
      maxLines: Setting.listDisplayMode === ListDisplayMode.GRID_DISPLAY ? 1 : 3
    })
  }

  @Builder
  EntryItem($$: SmbEntryView) {
    if ($$.list) {
      Row({ space: 12 }) {
        this.EntryCover({ entry: $$.entry, list: true })
        Column() {
          this.EntryText({ entry: $$.entry, list: $$.list })
        }.layoutWeight(1)
      }.width('100%').padding(10).borderRadius(LIBRARY_CARD_RADIUS)
      .backgroundColor(libraryCardBackground())
      .backdropBlur(Setting.listItemBackgroundBlur ? 150 : 0)
    } else {
      Column({ space: 8 }) {
        this.EntryCover({ entry: $$.entry, list: false })
        Column() {
          this.EntryText({ entry: $$.entry, list: $$.list })
        }.padding({ left: 8, right: 8, bottom: 10 })
      }.width('100%').borderRadius(LIBRARY_CARD_RADIUS)
      .backgroundColor(libraryCardBackground(true))
      .backdropBlur(Setting.listItemBackgroundBlur ? 150 : 0)
    }
  }

  @Builder
  ServerMenu(server: SmbServer) {
    Menu() {
      MenuItem({ content: $r('app.string.edit') }).onClick(() => this.edit(server))
      MenuItem({ content: $r('app.string.delete_connection') }).onClick(() => {
        this.pendingDelete = server
        this.deleteDialog.open()
      })
    }
  }

  @Computed
  get hasItems(): boolean {
    return this.server ? this.entries.length > 0 : this.servers.length > 0
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  build() {
    HdsNavDestination() {
      Column({ space: 12 }) {
        if (this.server) {
          NetworkDirectoryBar({
            connection: this.server.name,
            rootTitle: this.server.share,
            path: this.folder,
            loading: this.loading,
            scroller: this.directoryScroller,
            onOpenConnections: () => this.openConnections(),
            onOpenFolder: (path: string) => this.browse(this.server!, path),
            onPlayDisc: this.discIndexPath !== undefined ? () => this.playDisc() : undefined
          })
        }
        if (this.loading && this.hasItems) {
          LoadingProgress().width(24).height(24).color($r('app.color.main_color'))
        }
        if (this.error && this.hasItems) {
          Text(this.error)
            .fontSize(14)
            .fontColor($r('app.color.text_color'))
            .width('100%')
            .padding({ left: LIBRARY_PAGE_GUTTER, right: LIBRARY_PAGE_GUTTER })
        }
        if (!this.hasItems) {
          if (this.loading) {
            LibraryLoadingState()
          } else {
            LibraryEmptyState({
              title: this.error || (this.server ? $r('app.string.no_playable_files') :
                $r('app.string.smb_empty_title')),
              description: this.server || this.error ? undefined : $r('app.string.smb_empty_desc')
            })
          }
        } else if (this.server && Setting.listDisplayMode !== ListDisplayMode.LIST_DISPLAY) {
          WaterFlow({ scroller: this.scroller, layoutMode: WaterFlowLayoutMode.SLIDING_WINDOW }) {
            Repeat<SmbEntry>(this.entries).each((item: RepeatItem<SmbEntry>) => {
              FlowItem() {
                this.EntryItem({ entry: item.item, list: false })
              }
              .onClick(() => this.select(item.item)).enabled(!this.loading)
              .onVisibleAreaChange([0], (visible: boolean) => this.thumbnailVisibility(item.item, visible))
            })
              .key((item: SmbEntry) => `${this.directoryVersion}/${this.server?.id}/${this.folder}/${item.name}`)
              .virtualScroll()
          }
          .columnsTemplate('1fr '.repeat(this.columns()).trim())
          .columnsGap(LIBRARY_PAGE_GUTTER)
          .rowsGap(LIBRARY_PAGE_GUTTER)
          .padding({ left: LIBRARY_PAGE_GUTTER, right: LIBRARY_PAGE_GUTTER })
          .contentEndOffset(SafeHeight.bottomSafeHeight)
          .width('100%')
          .height('100%')
          .layoutWeight(1)
          .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
          .scrollBar(BarState.Off)
        } else {
          List({ scroller: this.scroller, space: LIBRARY_LIST_GAP }) {
            if (!this.server) {
              Repeat<SmbServer>(this.servers)
                .each((item: RepeatItem<SmbServer>) => {
                  ListItem() {
                    NetworkServerRow({
                      name: item.item.name,
                      address: `${item.item.host} / ${item.item.share}`,
                      onEdit: () => this.edit(item.item)
                    })
                  }.onClick(() => this.browse(item.item, item.item.initialPath ?? '')).enabled(!this.loading)
                  .bindContextMenu(this.ServerMenu(item.item), ResponseType.LongPress, {
                    systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
                      style: uiMaterial.ImmersiveStyle.ULTRA_THICK,
                    }) : undefined
                  })
                  .bindContextMenu(this.ServerMenu(item.item), ResponseType.RightClick, {
                    systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
                      style: uiMaterial.ImmersiveStyle.ULTRA_THICK,
                    }) : undefined
                  })
                })
                .key((item: SmbServer) => item.id).virtualScroll()
            } else {
              Repeat<SmbEntry>(this.entries)
                .each((item: RepeatItem<SmbEntry>) => {
                  ListItem() {
                    this.EntryItem({ entry: item.item, list: true })
                  }
                  .onClick(() => this.select(item.item)).enabled(!this.loading)
                  .onVisibleAreaChange([0], (visible: boolean) => this.thumbnailVisibility(item.item, visible))
                })
                .key((item: SmbEntry) => `${this.directoryVersion}/${this.server?.id}/${this.folder}/${item.name}`)
                .virtualScroll()
            }
          }
          .clip(false)
          .lanes(this.server ? this.columns() : Math.max(1, Math.floor(this.contentWidth / 500) + 1))
          .layoutWeight(1)
          .height('100%')
          .width('100%')
          .padding({ left: LIBRARY_PAGE_GUTTER, right: LIBRARY_PAGE_GUTTER })
          .contentEndOffset(SafeHeight.bottomSafeHeight)
          .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
          .chainAnimation(true)
          .scrollBar(BarState.Off)
        }
      }.width('100%').height('100%').clip(false)
      .onAreaChange((_old: Area, area: Area) => {
        this.contentWidth = Number(area.width)
      })
    }
    .titleBar(networkLibraryTitleBar('SMB', this.loading, () => this.edit(),
      this.server ? () => this.browse(this.server!, this.folder) : undefined))
    .backgroundImage(
      Setting.backgroundDropBlur > 0 && Setting.backgroundBlurImageSrc.length > 0 ? Setting.backgroundBlurImageSrc :
        Setting.backgroundImageSrc, ImageRepeat.NoRepeat)
    .backgroundImageSize(ImageSize.Cover)
    .backgroundImagePosition(Alignment.Center)
    .backgroundColor($r('app.color.start_window_background'))
    .bindToScrollable([this.scroller]) // 绑定导航组件和可滚动容器组件
    .dynamicHideTitleBar({
      hideTitleArea: false,
      hideBottomBuilder: true,
      hideStatusBar: false,
      mode: HideMode.SCROLL_UP_TO
    })
    .onBackPressed(() => {
      if (this.loading) {
        this.requestVersion++
        this.loading = false
        return true
      }
      if (this.server) {
        this.back();
        return true
      }
      return false
    })
    .onHidden(() => this.stopThumbnails())
    .onShown(() => {
      this.thumbnailActive = true
      this.entries.forEach((entry: SmbEntry) => {
        if (!this.covers[entry.name]) {
          this.thumbnailAttempted.delete(entry.name)
        }
        if (this.thumbnailVisible.has(entry.name)) {
          this.thumbnailVisibility(entry, true)
        }
      })
    })
  }

  private columns(): number {
    return Math.max(1, Math.floor(this.contentWidth / 500) +
      (Setting.listDisplayMode === ListDisplayMode.LIST_DISPLAY ? 1 : 2))
  }

  private reloadServers(): void {
    try {
      this.servers = SmbUtil.servers()
    } catch (error) {
      this.error = ToolsUtil.getStringResource($r('app.string.read_servers_failed').id)
    }
  }

  private edit(server?: SmbServer): void {
    SmbUtil.editingServer = server
    this.dialog.open()
  }

  private async removeServer(): Promise<void> {
    const server = this.pendingDelete
    if (!server) {
      return
    }
    try {
      await SmbUtil.remove(server.id)
      this.reloadServers()
    } catch (error) {
      this.error = ToolsUtil.getStringResource($r('app.string.delete_failed_retry').id)
    }
    this.pendingDelete = undefined
  }

  private async browse(server: SmbServer, folder: string): Promise<void> {
    const version = ++this.requestVersion
    this.loading = true
    this.error = ''
    try {
      const entries = await SmbUtil.list(server, folder)
      if (version !== this.requestVersion) {
        return
      }
      const hadItems = this.hasItems
      this.server = server
      this.stopThumbnails()
      this.thumbnailActive = true
      this.thumbnailVisible.clear()
      this.thumbnailAttempted.clear()
      this.covers = {}
      this.coverRatios = {}
      this.directoryVersion++
      this.folder = folder
      this.allEntries = entries
      this.discIndexPath = BluRayDirectory.networkIndexPath(folder, entries)
      this.entries = entries.filter((entry: SmbEntry) => entry.directory || SmbUtil.playable(entry.name, true))
      if (hadItems) {
        this.scroller.scrollTo({ xOffset: 0, yOffset: 0 })
      }
    } catch (error) {
      if (version === this.requestVersion) {
        this.error =
          error instanceof Error ? error.message : ToolsUtil.getStringResource($r('app.string.read_share_failed').id)
      }
    } finally {
      if (version === this.requestVersion) {
        this.loading = false
      }
    }
  }

  private back(): void {
    if (this.server && this.folder) {
      const slash = this.folder.lastIndexOf('/')
      this.browse(this.server, slash < 0 ? '' : this.folder.substring(0, slash))
      return
    }
    this.openConnections()
  }

  private openConnections(): void {
    this.requestVersion++
    this.stopThumbnails()
    this.server = undefined
    this.entries = []
    this.error = ''
    this.loading = false
  }

  private async metadata(entry: SmbEntry, candidates: SmbEntry[]): Promise<VideoMetadata> {
    const server = this.server!
    const path = this.folder ? `${this.folder}/${entry.name}` : entry.name
    const uri = SmbUtil.uri(server, path)
    const previous = this.recentItems.get(uri)
    if (previous) {
      return previous
    }
    const base = VideoInfoUtil.getVideoTitle(entry.name).toLowerCase()
    const subtitles = candidates.filter((file: SmbEntry) => {
      const lower = file.name.toLowerCase()
      const stem = VideoInfoUtil.splitFileName(lower).stem
      return !file.directory && file.size <= 8 * 1024 * 1024 && /\.(srt|ass|vtt)$/.test(lower) &&
        (stem === base || stem.startsWith(base + '.'))
    })
    const subtitle =
      subtitles.find((file: SmbEntry) => VideoInfoUtil.splitFileName(file.name).stem.toLowerCase() === base) ??
        subtitles[0]
    const subtitlePath = subtitle ? (this.folder ? `${this.folder}/${subtitle.name}` : subtitle.name) : ''
    const metadata = VideoInfoUtil.buildNetworkVideoMetadata(uri, await SmbUtil.fileId(uri), entry.name,
      ToolsUtil.formatFileSize(entry.size))
    metadata.smb_subtitle_uri = subtitle ? SmbUtil.uri(server, subtitlePath) : undefined
    metadata.external_subtitle_format = subtitle ? VideoInfoUtil.getExtension(subtitle.name) : ''
    return metadata
  }

  private async playDisc(): Promise<void> {
    const server = this.server
    const indexPath = this.discIndexPath
    if (!server || indexPath === undefined || this.loading) {
      return
    }
    const version = ++this.requestVersion
    this.loading = true
    this.error = ''
    try {
      const uri = SmbUtil.uri(server, indexPath)
      const previous = RecentPlayUtil.getRecentPlaybacks().find((item: VideoMetadata) => item.uri === uri)
      const root = indexPath.replace(/(?:^|\/)BDMV\/index\.bdmv$/, '')
      const title = root.substring(root.lastIndexOf('/') + 1) || server.name
      const item =
        previous ?? VideoInfoUtil.buildNetworkVideoMetadata(uri, await SmbUtil.fileId(uri), title, '')
      item.format = 'BDMV'
      item.has_video_track = true
      if (version !== this.requestVersion) {
        return
      }
      await ToolsUtil.routerWhere(this.pathStack, item, [item])
    } catch (_error) {
      if (version === this.requestVersion) {
        this.error =
          ToolsUtil.getStringResource($r('app.string.network_bluray_prepare_failed').id)
      }
    } finally {
      if (version === this.requestVersion) {
        this.loading = false
      }
    }
  }

  private async select(entry: SmbEntry): Promise<void> {
    if (!this.server || this.loading) {
      return
    }
    if (entry.directory) {
      await this.browse(this.server, this.folder ? `${this.folder}/${entry.name}` : entry.name)
      return
    }
    const version = ++this.requestVersion
    const server = this.server
    const folder = this.folder
    this.loading = true
    try {
      this.recentItems.clear()
      RecentPlayUtil.getRecentPlaybacks().forEach((file: VideoMetadata) => this.recentItems.set(file.uri, file))
      const candidates = this.allEntries.filter((file: SmbEntry) => !file.directory &&
        file.size <= 8 * 1024 * 1024 && /\.(srt|ass|vtt)$/i.test(file.name))
      const list: VideoMetadata[] = []
      for (const file of this.entries.filter((file: SmbEntry) => !file.directory)) {
        if (version !== this.requestVersion) {
          return
        }
        list.push(await this.metadata(file, candidates))
      }
      if (version !== this.requestVersion) {
        return
      }
      const selectedPath = folder ? `${folder}/${entry.name}` : entry.name
      const item = list.find((file: VideoMetadata) => file.uri === SmbUtil.uri(server, selectedPath))!
      await ToolsUtil.routerWhere(this.pathStack, item, list)
    } catch (error) {
      if (version === this.requestVersion) {
        this.error =
          error instanceof Error ? error.message : ToolsUtil.getStringResource($r('app.string.open_video_failed').id)
      }
    } finally {
      if (version === this.requestVersion) {
        this.loading = false
      }
    }
  }

  private stopThumbnails(): void {
    this.thumbnailVersion++
    this.thumbnailActive = false
    this.thumbnailQueue = []
    if (this.thumbnailUrl) {
      smbClose(this.thumbnailUrl)
      this.thumbnailUrl = ''
    }
  }

  private thumbnailVisibility(entry: SmbEntry, visible: boolean): void {
    if (entry.directory || IsoFileUtil.isIsoFile(entry.name)) {
      return
    }
    if (!visible) {
      this.thumbnailVisible.delete(entry.name)
      this.thumbnailQueue = this.thumbnailQueue.filter((file: SmbEntry) => file.name !== entry.name)
      return
    }
    this.thumbnailVisible.add(entry.name)
    if (!this.thumbnailActive || this.covers[entry.name] || this.thumbnailAttempted.has(entry.name) ||
      this.thumbnailQueue.some((file: SmbEntry) => file.name === entry.name)) {
      return
    }
    this.thumbnailQueue.push(entry)
    this.loadThumbnails()
  }

  private async loadThumbnails(): Promise<void> {
    if (this.thumbnailRunning) {
      return
    }
    this.thumbnailRunning = true
    try {
      while (this.thumbnailActive && this.server && this.thumbnailQueue.length > 0) {
        const entry = this.thumbnailQueue.shift()!
        if (!this.thumbnailVisible.has(entry.name)) {
          continue
        }
        const version = this.thumbnailVersion
        const path = this.folder ? `${this.folder}/${entry.name}` : entry.name
        const uri = SmbUtil.uri(this.server, path)
        this.thumbnailAttempted.add(entry.name)
        let url = ''
        try {
          const id = await SmbUtil.fileId(`${uri}:${entry.size}`)
          if (!id || version !== this.thumbnailVersion) {
            continue
          }
          const root = PathUtils.appContext!.cacheDir + '/'
          const filename = 'smb_cover_' + id + '.webp'
          let cached = false
          try {
            cached = await fs.access(root + filename)
          } catch (_) {
          }
          if (!cached) {
            url = await SmbUtil.open(uri)
            if (version !== this.thumbnailVersion) {
              continue
            }
            this.thumbnailUrl = url
            const result = await FFmpegThumbnailUtil.extractNetworkCover(url, 360)
            if (result.pixelMap) {
              if (version !== this.thumbnailVersion) {
                result.pixelMap.release()
                continue
              }
              cached = (await ImageStorage.savePixelMapToFile(root, filename, result.pixelMap,
                { releasePixelMap: true, deleteOnFail: true })).length > 0
            }
          }
          if (cached && version === this.thumbnailVersion) {
            const covers: Record<string, string> = {}
            Object.keys(this.covers).forEach((key: string) => {
              covers[key] = this.covers[key]
            })
            covers[entry.name] = PathUtils.pathToUri(root + filename)
            this.covers = covers
          }
        } catch (_) {
          // Keep the placeholder; retry only on an explicit directory refresh.
          if (version === this.thumbnailVersion) {
            salmonLogger.addLog('SmbPage', 'SMB 缩略图读取失败', true)
          }
        } finally {
          if (url) {
            smbClose(url)
          }
          if (this.thumbnailUrl === url) {
            this.thumbnailUrl = ''
          }
        }
      }
    } finally {
      this.thumbnailRunning = false
    }
  }
}
