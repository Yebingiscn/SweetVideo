import BluRayDirectory from '../../utils/BluRayDirectory'
import { ListDisplayMode } from '../../common/enum/DisplayMode'
import { InfoConfirmDialog } from '../../component/Dialog/InfoConfirmDialog'
import { WebDavServerDialog } from '../../component/Dialog/WebDavServerDialog'
import { WebDavEntry, WebDavServer } from '../../interfaces/WebDavInterface'
import { VideoMetadata } from '../../interfaces/VideoMetadataInterface'
import { SafeHeight, Setting } from '../../utils/ObservedUtil'
import RecentPlayUtil from '../../utils/RecentPlayUtil'
import WebDavUtil, { WebDavRequest } from '../../utils/WebDavUtil'
import WebDavAddress from '../../utils/WebDavAddress'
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

@ComponentV2
export struct WebDavPage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack()
  @Local servers: WebDavServer[] = []
  @Local server: WebDavServer | undefined = undefined
  @Local entries: WebDavEntry[] = []
  @Local folder: string = ''
  @Local discIndexPath: string | undefined = undefined
  @Local loading: boolean = false
  @Local error: string = ''
  @Local contentWidth: number = 360
  @Local directoryVersion: number = 0
  private request: WebDavRequest | undefined = undefined
  private allEntries: WebDavEntry[] = []
  private recentItems: Map<string, VideoMetadata> = new Map()
  private requestVersion: number = 0
  private pendingDelete: WebDavServer | undefined = undefined
  private scroller: Scroller = new Scroller()
  private directoryScroller: Scroller = new Scroller()
  private dialog: CustomDialogController = new CustomDialogController({
    builder: WebDavServerDialog({ onSaved: () => this.reloadServers() }),
    cornerRadius: 20,
    systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK
    }) : undefined,
    autoCancel: false
  })
  private deleteDialog: CustomDialogController = new CustomDialogController({
    builder: InfoConfirmDialog(
      { textInfo: $r('app.string.delete_webdav_connection'), confirm: () => this.removeServer() }),
    cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK
    }) : undefined
  })

  aboutToAppear(): void {
    this.reloadServers()
  }

  aboutToDisappear(): void {
    this.requestVersion++
    this.request?.close()
  }

  @Builder
  EntryCover(entry: WebDavEntry, list: boolean) {
    Stack() {
      SymbolGlyph(entry.directory ? $r('sys.symbol.folder') : $r('sys.symbol.play_round_triangle'))
        .fontSize(32).fontColor([$r('app.color.main_color')])
    }
    .width(list ? 112 : '100%')
    .aspectRatio(16 / 9)
    .backgroundColor($r('app.color.list_item_background'))
    .borderRadius(LIBRARY_CARD_RADIUS)
    .clip(true)
  }

  @Builder
  EntryText(entry: WebDavEntry) {
    NetworkItemText({
      title: entry.name,
      detail: entry.directory ? $r('app.string.folder') : ToolsUtil.formatFileSize(entry.size),
      maxLines: Setting.listDisplayMode === ListDisplayMode.GRID_DISPLAY ? 1 : 3
    })
  }

  @Builder
  EntryItem(entry: WebDavEntry, list: boolean) {
    if (list) {
      Row({ space: 12 }) {
        this.EntryCover(entry, true)
        Column() {
          this.EntryText(entry)
        }.layoutWeight(1)
      }.width('100%').padding(10).borderRadius(LIBRARY_CARD_RADIUS)
      .backgroundColor(libraryCardBackground())
      .backdropBlur(Setting.listItemBackgroundBlur ? 150 : 0)
    } else {
      Column({ space: 8 }) {
        this.EntryCover(entry, false)
        Column() {
          this.EntryText(entry)
        }.padding({ left: 8, right: 8, bottom: 10 })
      }.width('100%').borderRadius(LIBRARY_CARD_RADIUS)
      .backgroundColor(libraryCardBackground(true))
      .backdropBlur(Setting.listItemBackgroundBlur ? 150 : 0)
    }
  }

  @Builder
  ServerMenu(server: WebDavServer) {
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
            rootTitle: $r('app.string.root_folder'),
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
                $r('app.string.webdav_empty_title')),
              description: this.server || this.error ? undefined : $r('app.string.webdav_empty_desc')
            })
          }
        } else if (this.server && Setting.listDisplayMode !== ListDisplayMode.LIST_DISPLAY) {
          WaterFlow({ scroller: this.scroller, layoutMode: WaterFlowLayoutMode.SLIDING_WINDOW }) {
            Repeat<WebDavEntry>(this.entries).each((item: RepeatItem<WebDavEntry>) => {
              FlowItem() {
                this.EntryItem(item.item, false)
              }
              .onClick(() => this.select(item.item)).enabled(!this.loading)
            })
              .key((item: WebDavEntry) => `${this.directoryVersion}/${this.server?.id}/${this.folder}/${item.name}`)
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
              Repeat<WebDavServer>(this.servers)
                .each((item: RepeatItem<WebDavServer>) => {
                  ListItem() {
                    NetworkServerRow({
                      name: item.item.name,
                      address: item.item.baseUrl,
                      onEdit: () => this.edit(item.item)
                    })
                  }.onClick(() => this.browse(item.item, '')).enabled(!this.loading)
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
                .key((item: WebDavServer) => item.id).virtualScroll()
            } else {
              Repeat<WebDavEntry>(this.entries)
                .each((item: RepeatItem<WebDavEntry>) => {
                  ListItem() {
                    this.EntryItem(item.item, true)
                  }
                  .onClick(() => this.select(item.item)).enabled(!this.loading)
                })
                .key((item: WebDavEntry) => `${this.directoryVersion}/${this.server?.id}/${this.folder}/${item.name}`)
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
    .titleBar(networkLibraryTitleBar('WebDAV', this.loading, () => this.edit(),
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
        this.request?.close()
        this.loading = false
        return true
      }
      if (this.server) {
        this.back();
        return true
      }
      return false
    })
    .onHidden(() => {
      this.requestVersion++
      this.request?.close()
      this.loading = false
    })
  }

  private columns(): number {
    return Math.max(1, Math.floor(this.contentWidth / 500) +
      (Setting.listDisplayMode === ListDisplayMode.LIST_DISPLAY ? 1 : 2))
  }

  private reloadServers(): void {
    try {
      this.servers = WebDavUtil.servers()
    } catch (error) {
      this.error = ToolsUtil.getStringResource($r('app.string.read_servers_failed').id)
    }
  }

  private edit(server?: WebDavServer): void {
    WebDavUtil.editingServer = server
    this.dialog.open()
  }

  private async removeServer(): Promise<void> {
    const server = this.pendingDelete
    if (!server) {
      return
    }
    try {
      await WebDavUtil.remove(server.id)
      this.reloadServers()
    } catch (error) {
      this.error = ToolsUtil.getStringResource($r('app.string.delete_failed_retry').id)
    }
    this.pendingDelete = undefined
  }

  private async browse(server: WebDavServer, folder: string): Promise<void> {
    this.request?.close()
    const request = new WebDavRequest()
    this.request = request
    const version = ++this.requestVersion
    this.loading = true
    this.error = ''
    try {
      const entries = await WebDavUtil.list(server, folder, undefined, request)
      if (version !== this.requestVersion) {
        return
      }
      const hadItems = this.hasItems
      this.server = server
      this.directoryVersion++
      this.folder = folder
      this.allEntries = entries
      this.discIndexPath = BluRayDirectory.networkIndexPath(folder, entries)
      this.entries = entries.filter((entry: WebDavEntry) => entry.directory || SmbUtil.playable(entry.name))
      if (hadItems) {
        this.scroller.scrollTo({ xOffset: 0, yOffset: 0 })
      }
    } catch (error) {
      if (version === this.requestVersion) {
        this.error =
          error instanceof Error ? error.message : ToolsUtil.getStringResource($r('app.string.read_webdav_failed').id)
      }
    } finally {
      request.close()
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
    this.request?.close()
    this.server = undefined
    this.entries = []
    this.error = ''
    this.loading = false
  }

  private async metadata(entry: WebDavEntry): Promise<VideoMetadata> {
    const server = this.server!
    const path = this.folder ? `${this.folder}/${entry.name}` : entry.name
    const uri = WebDavAddress.uri(server, path)
    const previous = this.recentItems.get(uri)
    const base = VideoInfoUtil.getVideoTitle(entry.name).toLowerCase()
    const subtitles = this.allEntries.filter((file: WebDavEntry) => {
      const lower = file.name.toLowerCase()
      const stem = VideoInfoUtil.splitFileName(lower).stem
      return !file.directory && file.size <= 8 * 1024 * 1024 && /\.(srt|ass|vtt)$/.test(lower) &&
        (stem === base || stem.startsWith(base + '.'))
    })
    const subtitle =
      subtitles.find((file: WebDavEntry) => VideoInfoUtil.splitFileName(file.name).stem.toLowerCase() === base) ??
        subtitles[0]
    const subtitlePath = subtitle ? (this.folder ? `${this.folder}/${subtitle.name}` : subtitle.name) : ''
    const metadata = previous ?? VideoInfoUtil.buildNetworkVideoMetadata(uri, await WebDavUtil.fileId(uri), entry.name,
      ToolsUtil.formatFileSize(entry.size))
    metadata.webdav_subtitle_uri = subtitle ? WebDavAddress.uri(server, subtitlePath) : undefined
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
      const uri = WebDavAddress.uri(server, indexPath)
      const previous = RecentPlayUtil.getRecentPlaybacks().find((item: VideoMetadata) => item.uri === uri)
      const root = indexPath.replace(/(?:^|\/)BDMV\/index\.bdmv$/, '')
      const title = root.substring(root.lastIndexOf('/') + 1) || server.name
      const item =
        previous ?? VideoInfoUtil.buildNetworkVideoMetadata(uri, await WebDavUtil.fileId(uri), title, '')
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

  private async select(entry: WebDavEntry): Promise<void> {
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
      const list = await Promise.all(this.entries.filter((file: WebDavEntry) => !file.directory)
        .map((file: WebDavEntry) => this.metadata(file)))
      if (version !== this.requestVersion) {
        return
      }
      const selectedPath = folder ? `${folder}/${entry.name}` : entry.name
      const item = list.find((file: VideoMetadata) => file.uri === WebDavAddress.uri(server, selectedPath))!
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
}
