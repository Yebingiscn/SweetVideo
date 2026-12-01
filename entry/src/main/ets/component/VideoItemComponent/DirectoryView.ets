import { FolderContextMenu, FolderMenuActions } from '../FileFolderComponent/FileFolderSelectBuilder'
import { HiCar } from '../../utils/HiCarUtil'
import { VideoMetadata } from '../../interfaces/VideoMetadataInterface'
import { PathUtils } from '../../utils/PathUtils'
import { FileFolder } from '../../interfaces/FileFolderInterface'
import Preferences from '../../database/Preferences'
import { CoverLayoutMode, ListDisplayMode } from '../../common/enum/DisplayMode'
import { SafeHeight, Setting } from '../../utils/ObservedUtil'
import VideoCardItem from './VideoCardItemComponent'
import VideoListItem from './VideoListItemComponent'
import { Binding, curves, uiMaterial, UIUtils } from '@kit.ArkUI'
import KnockShareUtil from '../../utils/KnockShareUtil'
import FolderDirectory, { DirectoryEntry } from '../../utils/FolderDirectory'
import DirectoryHero, { DirectoryRect } from '../../utils/DirectoryHero'
import { VideoListController } from '../../controller/VideoListController'
import { ImageFancyModifier } from '../../common/AttributeModifierConfig'
import { LibraryItemFocus, LibraryKeyboard } from '../../utils/KeyboardShortcuts'
import { MaterialCapability } from '../../common/MaterialCapability'
import MediaSortUtil from '../../utils/MediaSortUtil'
import { FULL_ALPHABET } from '../../utils/NameSortUtil'
import { getVideoListPaddingForIndexer, VideoAlphabetIndexerBuilder } from './VideoAlphabetIndexerBuilder'

enum DirectoryCoverPlacement {
  LIST,
  CARD,
  HEADER,
  HERO
}

@ComponentV2
export struct DirectoryView {
  @Consumer() folderMenuActions: FolderMenuActions = new FolderMenuActions()
  @Consumer() libraryKeyboard: LibraryKeyboard = new LibraryKeyboard()
  @Param videoListController: VideoListController = new VideoListController()
  @Param searchValue: string = ''
  @Param indexerOnLeft: boolean = false
  @Local _searchValue: string = ''
  @Param directoryVideos: VideoMetadata[] = []
  @Param directoryLayout: ListDisplayMode = Setting.listDisplayMode
  @Param directoryCoverLayout: CoverLayoutMode = Setting.coverLayout
  @Param _delMultipleList: VideoMetadata[] = []
  @Param coverRefreshDate: string = ''
  @Param coverRefreshToken: number = 0
  @Consumer() file_folder_list: FileFolder[] = []
  @BuilderParam menuBuilder: (item: VideoMetadata | undefined) => void
  @Event onVideoTap: (item: VideoMetadata, list?: VideoMetadata[]) => Promise<void> = async () => {
  }
  @Local directoryEntries: DirectoryEntry[] = []
  @Local directoryAlphabet: string[] = []
  @Local directoryIndexerSelected: number = 0
  @Local directoryHero: DirectoryHero | undefined = undefined
  @Local directorySharedFolderDate: string = ''
  private directoryIndex: FolderDirectory = new FolderDirectory([])
  private directoryIndexDirty: boolean = true
  private directoryLetters: string[] = []
  private directoryLetterIndexes: Map<string, number> = new Map()
  private directoryRestoreTimer: number | undefined = undefined
  private directoryNavigationTimer: number | undefined = undefined
  private directoryHeroTimer: number | undefined = undefined
  private directoryAlive: boolean = false
  private directorySortVersion: number = 0
  private directoryKeyboardTimer: number = 0

  @Event menuOptions: (item: VideoMetadata, response: ResponseType) => ContextMenuOptions = () => ({})

  @Event onSearchValueChange: (v: string) => void = () => {
  }

  @Event onScrollDirectionChange: (isUp: boolean) => void = () => {
  }

  @Event onDirectoryFolderChange: (date: string) => void = () => {
  }

  aboutToAppear(): void {
    this._searchValue = this.searchValue
    this.directoryAlive = true
    this.rebuildDirectory()
  }

  aboutToDisappear(): void {
    this.videoListController.directoryFolderSelection = undefined
    this.videoListController.directorySelectableFolderDates = []
    clearTimeout(this.directoryKeyboardTimer)
    this.directoryAlive = false
    this.directorySortVersion++
    if (this.directoryRestoreTimer !== undefined) {
      clearTimeout(this.directoryRestoreTimer)
    }
    if (this.directoryNavigationTimer !== undefined) {
      clearTimeout(this.directoryNavigationTimer)
    }
    if (this.directoryHeroTimer !== undefined) {
      clearTimeout(this.directoryHeroTimer)
    }
    this.directoryHero = undefined
    this.videoListController.directoryTransitioning = false
  }

  @Monitor('searchValue')
  onSearchValueMonitor(): void {
    this.closeFolderSelection()
    this._searchValue = this.searchValue
  }

  @Monitor('file_folder_list')
  onDirectoryLibraryChanged(): void {
    this.directoryIndexDirty = true
    this.rebuildDirectory()
  }

  @Monitor('videoListController.folder', 'directoryVideos', 'videoListController.videoDataSource.revision',
    'videoListController.directoryOverview', 'videoListController.directoryMode', '_searchValue')
  rebuildDirectory(): void {
    if (!this.videoListController.directoryMode) {
      if (this.directoryHeroTimer !== undefined) {
        clearTimeout(this.directoryHeroTimer)
        this.directoryHeroTimer = undefined
      }
      this.directoryHero = undefined
      this.videoListController.directoryTransitioning = false
      return
    }
    if (this.directoryIndexDirty) {
      this.directoryIndex = FolderDirectory.forLibrary(this.file_folder_list)
      this.directoryIndexDirty = false
    }
    const folderDate = this.videoListController.directoryOverview ? null : this.videoListController.folder?.date ?? null
    const entries = this.directoryIndex.entries(folderDate,
      this.videoListController.videoDataSource.data, this._searchValue,
      this.videoListController.videoDataSource.revision)
    if (entries === this.directoryEntries) {
      return
    }
    this.directoryEntries = entries
    this.rebuildDirectoryAlphabet()
    const selected = this.videoListController.directoryFolderSelection
    if (selected) {
      const dates = this.selectableFolderDates()
      const visible = new Set(dates)
      this.videoListController.directorySelectableFolderDates = dates
      this.videoListController.directoryFolderSelection =
        new Set(Array.from(selected).filter(date => visible.has(date)))
    }
    if (this.directoryEntries.length > 0) {
      // Repeat 会复用目录滚动节点，切换后主动恢复位置，不依赖 onAppear 再次触发。
      this.restoreDirectoryScroll(this.directoryKey())
    }
  }

  @Monitor('videoListController.directoryRequest')
  onDirectoryRequested(): void {
    if (this.directoryNavigationTimer !== undefined) {
      clearTimeout(this.directoryNavigationTimer)
    }
    // 退出本次状态监听的刷新周期后再切换，让起止布局都在显式动画中配对。
    this.directoryNavigationTimer = setTimeout(() => {
      this.directoryNavigationTimer = undefined
      if (this.directoryAlive) {
        this.navigateDirectory(this.videoListController.directoryTarget || null)
      }
    }, 0)
  }

  @Monitor('directoryLayout', 'directoryCoverLayout', 'videoListController.listLine')
  onDirectoryLayoutChanged(): void {
    if (this.videoListController.directoryMode && this.directoryEntries.length > 0) {
      this.restoreDirectoryScroll(this.directoryKey())
    }
  }

  @Builder
  DirectoryCoverImagesBuilder(folder: Binding<FileFolder>) {
    Image($r('app.media.sweet_video_alt'))
      .attributeModifier(new ImageFancyModifier(12, '100%', '100%'))
    if (this.directoryIndex.coverDates(folder.value.date).length === 1) {
      Image(PathUtils.coverUri(this.directoryIndex.coverDates(folder.value.date)[0]))
        .dynamicRangeMode(DynamicRangeMode.CONSTRAINT)
        .attributeModifier(new ImageFancyModifier(12, '100%', '100%'))
    } else if (this.directoryIndex.coverDates(folder.value.date).length > 1) {
      // 按实际封面数量排布：两张左右分栏，三张左大右小，四张四格。
      Repeat<string>(this.directoryIndex.coverDates(folder.value.date))
        .each((cover: RepeatItem<string>) => {
          Image(PathUtils.coverUri(cover.item))
            .dynamicRangeMode(DynamicRangeMode.CONSTRAINT)
            .draggable(false)
            .autoResize(true)
            .width('50%')
            .height(this.directoryIndex.coverDates(folder.value.date).length === 2 ||
              (this.directoryIndex.coverDates(folder.value.date).length === 3 && cover.index === 0) ? '100%' : '50%')
            .objectFit(ImageFit.Cover)
            .position({
              x: `${this.directoryIndex.coverDates(folder.value.date).length === 3 ? (cover.index === 0 ? 0 : 50) :
                (cover.index % 2) * 50}%`,
              y: `${this.directoryIndex.coverDates(folder.value.date).length === 2 || cover.index === 0 ? 0 :
                (this.directoryIndex.coverDates(folder.value.date).length === 3 ? cover.index - 1 :
                  Math.floor(cover.index / 2)) * 50}%`
            })
        })
        .key((date: string) => date)
    }
  }

  @Builder
  DirectoryCoverBuilder(folder: Binding<FileFolder>, placement: DirectoryCoverPlacement) {
    Stack({ alignContent: Alignment.BottomEnd }) {
      if (placement === DirectoryCoverPlacement.HERO) {
        // 固定拼图画布，只变换绘制结果；外层维持裁剪和徽标尺寸，结束时不跳变。
        Stack({ alignContent: Alignment.BottomEnd }) {
          this.DirectoryCoverImagesBuilder(folder)
        }
        .width(this.directoryHero?.transformCover ? this.directoryHero.coverBaseWidth : '100%')
        .height(this.directoryHero?.transformCover ? this.directoryHero.coverBaseHeight : '100%')
        .position({ x: 0, y: 0 })
        .scale({
          x: this.directoryHero?.transformCover ? this.directoryHero.coverScaleX : 1,
          y: this.directoryHero?.transformCover ? this.directoryHero.coverScaleY : 1,
          centerX: 0,
          centerY: 0
        })
        .renderGroup(true)
      } else {
        this.DirectoryCoverImagesBuilder(folder)
      }
      if (this.videoListController.directoryFolderSelection &&
        (placement === DirectoryCoverPlacement.LIST || placement === DirectoryCoverPlacement.CARD)) {
        Checkbox()
          .select(this.videoListController.directoryFolderSelection?.has(folder.value.date) ?? false)
          .enabled(folder.value.name !== '首页')
          .selectedColor($r('app.color.main_color'))
          .width(22)
          .height(22)
          .margin(8)
          .hitTestBehavior(HitTestMode.None)
          .focusable(false)
      } else {
        SymbolGlyph($r('sys.symbol.folder'))
          .fontSize(14)
          .fontColor([$r('app.color.main_color')])
          .padding(5)
          .backgroundColor($r('app.color.start_window_background'))
          .borderRadius(10)
          .margin(6)
      }
    }
    .width(placement === DirectoryCoverPlacement.LIST ?
      (this.directoryCoverLayout === CoverLayoutMode.VERTICAL_PLATE ? 85 : 110) :
      placement === DirectoryCoverPlacement.HEADER ? 72 :
        placement === DirectoryCoverPlacement.HERO ? this.directoryHero?.coverWidth ?? 0 : '100%')
    .height(placement === DirectoryCoverPlacement.LIST ? 110 :
      placement === DirectoryCoverPlacement.HEADER ? 72 :
        placement === DirectoryCoverPlacement.HERO ? this.directoryHero?.coverHeight ?? 0 :
          this.directoryLayout === ListDisplayMode.GRID_DISPLAY ? 100 : 200)
    .position(placement === DirectoryCoverPlacement.HERO ? { x: 0, y: 0 } : undefined)
    .translate(placement === DirectoryCoverPlacement.HERO ?
      { x: this.directoryHero?.coverX ?? 0, y: this.directoryHero?.coverY ?? 0 } : { x: 0, y: 0 })
    .id(placement === DirectoryCoverPlacement.HEADER ? 'directory-header:cover' :
      placement === DirectoryCoverPlacement.HERO ? 'directory-hero:cover' : `directory-card:${folder.value.date}:cover`)
    .opacity(placement !== DirectoryCoverPlacement.HERO &&
      this.directoryHero?.folder.date === folder.value.date && this.directoryHero.contentHidden ? 0 : 1)
    .backgroundColor($r('app.color.search_component_blur'))
    .borderRadius(12)
    .clip(true)
  }

  @Builder
  DirectoryFolderMenu(folder: FileFolder) {
    FolderContextMenu(folder, this.folderMenuActions, this.videoListController.directoryFolderSelection !== undefined,
      () => this.startFolderSelection(folder), () => this.closeFolderSelection(),
      async (item: VideoMetadata, list: VideoMetadata[]) => {
        if (!this.folderMenuActions.deleting) {
          await this.onVideoTap(item, list)
        }
      })
  }

  @Builder
  DirectoryFolderListBuilder(folder: Binding<FileFolder>) {
    Row({ space: 16 }) {
      this.DirectoryCoverBuilder(folder, DirectoryCoverPlacement.LIST)

      Column({ space: 8 }) {
        Text(folder.value.name)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_color'))
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .id(`directory-card:${folder.value.date}:title`)
          .opacity(this.directoryHero?.folder.date === folder.value.date && this.directoryHero.contentHidden ? 0 : 1)
        Text($r('app.string.directory_item_count', folder.value.video_list.length,
          this.directoryIndex.childFolders(folder.value.date).length))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .id(`directory-card:${folder.value.date}:info`)
          .opacity(this.directoryHero?.folder.date === folder.value.date && this.directoryHero.contentHidden ? 0 : 1)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }
    .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.8 })
    .width('100%')
    .accessibilityText($r('app.string.directory_folder_accessibility', folder.value.name,
      folder.value.video_list.length, this.directoryIndex.childFolders(folder.value.date).length))
    .bindContextMenu(this.DirectoryFolderMenu(folder.value), ResponseType.LongPress, {
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK,
      }) : undefined
    })
    .bindContextMenu(this.DirectoryFolderMenu(folder.value), ResponseType.RightClick, {
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK,
      }) : undefined
    })
    .backdropBlur(Setting.listItemBackgroundBlur ? 150 : 0)
    .borderRadius(12)
  }

  @Builder
  DirectoryFolderCardBuilder(folder: Binding<FileFolder>) {
    Column({ space: 6 }) {
      this.DirectoryCoverBuilder(folder, DirectoryCoverPlacement.CARD)

      Text(folder.value.name)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_color'))
        .width('100%')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .id(`directory-card:${folder.value.date}:title`)
        .opacity(this.directoryHero?.folder.date === folder.value.date && this.directoryHero.contentHidden ? 0 : 1)
        .padding({ left: 5 })
      Text($r('app.string.directory_item_count', folder.value.video_list.length,
        this.directoryIndex.childFolders(folder.value.date).length))
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .id(`directory-card:${folder.value.date}:info`)
        .opacity(this.directoryHero?.folder.date === folder.value.date && this.directoryHero.contentHidden ? 0 : 1)
        .padding({ left: 5 })
    }
    .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.8 })
    .borderRadius(12)
    .backdropBlur(Setting.listItemBackgroundBlur ? 150 : 0)
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ bottom: 12 })
    .accessibilityText($r('app.string.directory_folder_accessibility', folder.value.name,
      folder.value.video_list.length, this.directoryIndex.childFolders(folder.value.date).length))
    .bindContextMenu(this.DirectoryFolderMenu(folder.value), ResponseType.LongPress, {
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK,
      }) : undefined
    })
    .bindContextMenu(this.DirectoryFolderMenu(folder.value), ResponseType.RightClick, {
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK,
      }) : undefined
    })
  }

  @Computed
  get selectionCountLabel(): Resource | undefined {
    const selected = this.videoListController.directoryFolderSelection
    return selected ? $r('app.string.folder_selection_count', selected.size) : undefined
  }

  @Builder
  DirectoryHeaderBuilder() {
    Row({ space: 14 }) {
      if (this.videoListController.directoryOverview) {
        Column({ space: 6 }) {
          Text($r('app.string.directory_all_folders'))
            .fontSize(22).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_color'))
          Text(this.selectionCountLabel ?? $r('app.string.directory_root_count', this.directoryIndex.childFolders(null).length))
            .fontSize(13).fontColor($r('sys.color.font_secondary'))
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      } else {
        Repeat<FileFolder>([this.videoListController.folder])
          .each((folder: RepeatItem<FileFolder>) => {
            Row({ space: 14 }) {
              this.DirectoryCoverBuilder(UIUtils.makeBinding<FileFolder>(() => folder.item),
                DirectoryCoverPlacement.HEADER)

              Column({ space: 6 }) {
                Text(folder.item.name)
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_color'))
                  .width('100%')
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .id('directory-header:title')
                  .opacity(
                    this.directoryHero?.folder.date === folder.item.date && this.directoryHero.contentHidden ? 0 : 1)
                Text(this.selectionCountLabel ?? $r('app.string.directory_item_count', folder.item.video_list.length,
                  this.directoryIndex.childFolders(folder.item.date).length))
                  .fontSize(13)
                  .fontColor($r('sys.color.font_secondary'))
                  .width('100%')
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .id('directory-header:info')
                  .opacity(
                    this.directoryHero?.folder.date === folder.item.date && this.directoryHero.contentHidden ? 0 : 1)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }.width('100%')
          })
          .key((folder: FileFolder) => folder.date + folder.name)
      }
    }
    .width('100%')
    .height(88)
    .padding({ left: 16, right: 16, bottom: 16 })
    .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.8 })
    .attributeModifier(new LibraryItemFocus(this.libraryKeyboard, 'directory-header', '', () => {
      this.libraryKeyboard.directoryNavigation = true
      this.videoListController.requestDirectoryBack()
    }))
    .onClick(() => {
      this.videoListController.requestDirectoryBack()
    })
  }

  @Builder
  DirectoryVideoBuilder(video: Binding<VideoMetadata>) {
    if (this.directoryLayout === ListDisplayMode.LIST_DISPLAY) {
      VideoListItem({
        item: video.value,
        delMultipleList: this._delMultipleList,
        coverRefreshDate: this.coverRefreshDate,
        coverRefreshToken: this.coverRefreshToken,
        coverTransition: false
      })
        .bindContextMenu(this.menuBuilder(video.value), ResponseType.LongPress,
          this.menuOptions(video.value, ResponseType.LongPress))
        .bindContextMenu(this.menuBuilder(video.value), ResponseType.RightClick,
          this.menuOptions(video.value, ResponseType.RightClick))
    } else {
      VideoCardItem({
        item: video.value,
        delMultipleList: this._delMultipleList,
        coverRefreshDate: this.coverRefreshDate,
        coverRefreshToken: this.coverRefreshToken,
        coverTransition: false
      })
        .bindContextMenu(this.menuBuilder(video.value), ResponseType.LongPress,
          this.menuOptions(video.value, ResponseType.LongPress))
        .bindContextMenu(this.menuBuilder(video.value), ResponseType.RightClick,
          this.menuOptions(video.value, ResponseType.RightClick))
    }
  }

  @Builder
  DirectoryEntryContentBuilder(entry: RepeatItem<DirectoryEntry>) {
    if (entry.item.folder) {
      if (this.directoryLayout === ListDisplayMode.LIST_DISPLAY) {
        this.DirectoryFolderListBuilder(UIUtils.makeBinding<FileFolder>(() => entry.item.folder!))
      } else {
        this.DirectoryFolderCardBuilder(UIUtils.makeBinding<FileFolder>(() => entry.item.folder!))
      }
    } else if (entry.item.video) {
      this.DirectoryVideoBuilder(UIUtils.makeBinding<VideoMetadata>(() => entry.item.video!))
    }
  }

  @Builder
  DirectoryFlowEntryBuilder(entry: RepeatItem<DirectoryEntry>) {
    FlowItem() {
      this.DirectoryEntryContentBuilder(entry)
    }
    .width('100%')
    .borderRadius(12)
    .backgroundColor(Setting.listItemBackgroundBlur ? undefined :
      (Setting.backgroundImageSrc.length > 0 ? $r('app.color.start_window_background_blur') :
        $r('app.color.start_window_background')))
    .clickEffect(this.videoClickEffect(entry.item.video))
    .attributeModifier(new LibraryItemFocus(this.libraryKeyboard, entry.item.folder ? 'directory-folder' : 'video',
      entry.item.folder?.date ?? entry.item.video!.date, () => this.activateDirectoryEntry(entry.item)))
    .enabled(!this.videoListController.directoryFolderSelection || entry.item.folder !== undefined)
    .gesture(TapGesture({ count: 1, fingers: 1 }).onAction(() => this.activateDirectoryEntry(entry.item, false)))
    .onAreaChange((_old: Area, area: Area) => {
      if (entry.item.video) {
        KnockShareUtil.updateVideoRegion(entry.item.video, area)
      }
    })
    .onVisibleAreaChange([0], (visible: boolean) => {
      if (entry.item.video) {
        KnockShareUtil.setVideoRegionVisible(entry.item.video.date, visible)
      }
    })
  }

  @Builder
  DirectoryEntryBuilder(entry: RepeatItem<DirectoryEntry>) {
    ListItem() {
      this.DirectoryEntryContentBuilder(entry)
    }
    .width('100%')
    .borderRadius(12)
    .backgroundColor(Setting.listItemBackgroundBlur ? undefined :
      (Setting.backgroundImageSrc.length > 0 ? $r('app.color.start_window_background_blur') :
        $r('app.color.start_window_background')))
    .clickEffect(this.videoClickEffect(entry.item.video))
    .attributeModifier(new LibraryItemFocus(this.libraryKeyboard, entry.item.folder ? 'directory-folder' : 'video',
      entry.item.folder?.date ?? entry.item.video!.date, () => this.activateDirectoryEntry(entry.item)))
    .enabled(!this.videoListController.directoryFolderSelection || entry.item.folder !== undefined)
    .gesture(TapGesture({ count: 1, fingers: 1 }).onAction(() => this.activateDirectoryEntry(entry.item, false)))
    .onAreaChange((_old: Area, area: Area) => {
      if (entry.item.video) {
        KnockShareUtil.updateVideoRegion(entry.item.video, area)
      }
    })
    .onVisibleAreaChange([0], (visible: boolean) => {
      if (entry.item.video) {
        KnockShareUtil.setVideoRegionVisible(entry.item.video.date, visible)
      }
    })
  }

  @Builder
  DirectoryRepeatedEntryBuilder(entry: RepeatItem<DirectoryEntry>) {
    if (this.directoryLayout === ListDisplayMode.CARD_DISPLAY) {
      this.DirectoryFlowEntryBuilder(entry)
    } else {
      this.DirectoryEntryBuilder(entry)
    }
  }

  @Builder
  DirectoryEntriesBuilder() {
    Repeat<DirectoryEntry>(this.directoryEntries)
      .each((entry: RepeatItem<DirectoryEntry>) => {
        this.DirectoryRepeatedEntryBuilder(entry)
      })
      .template('folder', (entry: RepeatItem<DirectoryEntry>) => {
        this.DirectoryRepeatedEntryBuilder(entry)
      })
      .template('video', (entry: RepeatItem<DirectoryEntry>) => {
        this.DirectoryRepeatedEntryBuilder(entry)
      })
      .templateId((entry: DirectoryEntry) => entry.folder ? 'folder' : 'video')
      .key((entry: DirectoryEntry) => entry.key)
      .virtualScroll()
  }

  @Builder
  DirectoryBottomSpaceBuilder() {
    Blank().height(SafeHeight.bottomSafeHeight + 80)
  }

  @Builder
  DirectoryContentBuilder() {
    Column() {
      this.DirectoryHeaderBuilder()
      if (this.directoryEntries.length === 0) {
        Column({ space: 12 }) {
          Text(this._searchValue.length > 0 ? $r('app.string.directory_search_empty') :
            $r('app.string.directory_empty'))
            .fontSize(17).fontColor($r('sys.color.font_secondary'))
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      } else {
        Row() {
          Repeat<string>([this.directoryKey()])
            .each((directory: RepeatItem<string>) => {
              if (this.directoryLayout === ListDisplayMode.CARD_DISPLAY) {
                WaterFlow({
                  scroller: this.videoListController.directoryWaterFlowScroller,
                  layoutMode: WaterFlowLayoutMode.SLIDING_WINDOW,
                  footer: this.DirectoryBottomSpaceBuilder
                }) {
                  this.DirectoryEntriesBuilder()
                }
                .columnsTemplate('1fr '.repeat(this.videoListController.listLine).trim())
                .columnsGap(16)
                .rowsGap(16)
                .padding(getVideoListPaddingForIndexer(this.directoryAlphabet.length > 0, this.indexerOnLeft))
                .scrollBar(BarState.Off)
                .edgeEffect(EdgeEffect.Spring)
                .height('100%')
                .layoutWeight(1)
                .onAppear(() => {
                  this.restoreDirectoryScroll(directory.item)
                })
                .onScrollIndex((first: number) => {
                  this.saveDirectoryScrollIndex(directory.item, first)
                })
                .onDidScroll(() => {
                  this.saveDirectoryScrollOffset(directory.item)
                })
              } else {
                List({
                  scroller: this.videoListController.directoryScroller, space: 16,
                  initialIndex: Math.min(this.videoListController.directoryFirstIndexes.get(directory.item) ?? 0,
                    this.directoryEntries.length - 1)
                }) {
                  this.DirectoryEntriesBuilder()
                }
                .lanes(this.videoListController.listLine, 16)
                .padding(getVideoListPaddingForIndexer(this.directoryAlphabet.length > 0, this.indexerOnLeft))
                .contentEndOffset(SafeHeight.bottomSafeHeight + 80)
                .scrollBar(BarState.Off)
                .edgeEffect(EdgeEffect.Spring)
                .height('100%')
                .layoutWeight(1)
                .onAppear(() => {
                  this.restoreDirectoryScroll(directory.item)
                })
                .onScrollIndex((first: number) => {
                  this.saveDirectoryScrollIndex(directory.item, first)
                })
                .onDidScroll(() => {
                  this.saveDirectoryScrollOffset(directory.item)
                })
              }
            })
            // 这里只按目录 key 重建滚动容器；虚拟化由容器内部的条目 Repeat 负责。
            .key((key: string) => key)

          if (this.directoryAlphabet.length > 0) {
            VideoAlphabetIndexerBuilder({
              letters: this.directoryAlphabet,
              selected: this.directoryIndexerSelected,
              alignLeft: this.indexerOnLeft,
              onSelect: (index: number) => this.scrollToDirectoryLetter(index)
            })
          }
        }
        .width('100%')
        .layoutWeight(1)
        .alignItems(VerticalAlign.Top)
        .reverse(this.indexerOnLeft)
      }
    }
    .padding({ top: (HiCar.enabled ? 80 : SafeHeight.topSafeHeight + 100) })
    .width('100%').height('100%')
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.DirectoryContentBuilder()
      if (this.directoryHero) {
        this.DirectoryHeroBuilder(this.directoryHero)
      }
    }
    .width('100%').height('100%').id('directory-motion-root')
  }

  @Builder
  DirectoryHeroBuilder(hero: DirectoryHero) {
    Stack({ alignContent: Alignment.TopStart }) {
      this.DirectoryCoverBuilder(UIUtils.makeBinding<FileFolder>(() => hero.folder), DirectoryCoverPlacement.HERO)

      Text(hero.folder.name)
        .fontSize(hero.titleFontSize)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_color'))
        .width(hero.titleWidth)
        .maxLines(hero.titleMaxLines)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .scale({
          x: hero.titleScale,
          y: hero.titleScale,
          centerX: 0,
          centerY: 0
        })
        .position({ x: 0, y: 0 })
        .translate({ x: hero.titleX, y: hero.titleY })
        .renderGroup(true)

      Text($r('app.string.directory_item_count', hero.folder.video_list.length, hero.childFolderCount))
        .fontSize(hero.infoFontSize)
        .fontColor($r('sys.color.font_secondary'))
        .width(hero.transformInfo ? hero.infoBaseWidth : hero.infoWidth)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .scale({
          x: hero.infoScale,
          y: hero.infoScale,
          centerX: 0,
          centerY: 0
        })
        .position({ x: 0, y: 0 })
        .translate({ x: hero.infoX, y: hero.infoY })
        .renderGroup(true)
        .id('directory-hero:info')
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
    .zIndex(2)
    .opacity(hero.contentHidden ? 1 : 0)
  }

  private rebuildDirectoryAlphabet(): void {
    this.directoryLetterIndexes.clear()
    this.directoryLetters = this.directoryEntries.map((entry: DirectoryEntry, index: number) => {
      const letter = entry.folder ? MediaSortUtil.getFirstLetter(entry.folder.name) :
        MediaSortUtil.getFirstLetterForVideo(entry.video!)
      if (!this.directoryLetterIndexes.has(letter)) {
        this.directoryLetterIndexes.set(letter, index)
      }
      return letter
    })
    this.directoryAlphabet = FULL_ALPHABET.filter(letter => this.directoryLetterIndexes.has(letter))
    const first = this.videoListController.directoryFirstIndexes.get(this.directoryKey()) ?? 0
    const index = Math.min(first, this.directoryLetters.length - 1)
    this.directoryIndexerSelected = Math.max(0, this.directoryAlphabet.indexOf(this.directoryLetters[index]))
  }

  private scrollToDirectoryLetter(index: number): void {
    const target = this.directoryLetterIndexes.get(this.directoryAlphabet[index])
    if (target === undefined || this.videoListController.directoryTransitioning) {
      return
    }
    if (this.directoryRestoreTimer !== undefined) {
      clearTimeout(this.directoryRestoreTimer)
      this.directoryRestoreTimer = undefined
    }
    this.directoryIndexerSelected = index
    this.videoListController.getActiveScroller().scrollToIndex(target, false, ScrollAlign.START)
  }

  private saveDirectoryScrollIndex(key: string, first: number): void {
    if (key !== this.directoryKey()) {
      return
    }
    const index = this.directoryAlphabet.indexOf(this.directoryLetters[first])
    if (index >= 0 && this.directoryIndexerSelected !== index) {
      this.directoryIndexerSelected = index
    }
    if (!this.videoListController.directoryTransitioning && this.directoryRestoreTimer === undefined) {
      this.videoListController.directoryFirstIndexes.set(key, first)
    }
  }

  private saveDirectoryScrollOffset(key: string): void {
    if (key === this.directoryKey() && !this.videoListController.directoryTransitioning &&
      this.directoryRestoreTimer === undefined) {
      this.videoListController.directoryOffsets.set(key,
        Math.abs(this.videoListController.getActiveScroller().currentOffset().yOffset))
    }
  }

  private directoryKey(): string {
    const folderKey = this.videoListController.directoryOverview ? '__directory_root__' :
      this.videoListController.folder?.date ?? ''
    return `${folderKey}:${this.directoryLayout}:${this.directoryCoverLayout}:${this.videoListController.listLine}`
  }

  private activateDirectoryEntry(entry: DirectoryEntry, keyboard: boolean = true): void {
    if (this.folderMenuActions.deleting || this.videoListController.directoryTransitioning) {
      return
    }
    const selected = this.videoListController.directoryFolderSelection
    if (selected) {
      if (entry.folder && entry.folder.name !== '首页') {
        const dates = new Set(selected)
        if (!dates.delete(entry.folder.date)) {
          dates.add(entry.folder.date)
        }
        this.videoListController.directoryFolderSelection = dates
      }
      return
    }
    if (entry.folder) {
      this.libraryKeyboard.directoryNavigation = keyboard
      this.videoListController.requestDirectory(entry.folder.date)
    } else if (entry.video) {
      this.onVideoTap(entry.video).catch(() => {
      })
    }
  }

  private selectableFolderDates(): string[] {
    const dates: string[] = []
    for (const entry of this.directoryEntries) {
      if (entry.folder && entry.folder.name !== '首页') {
        dates.push(entry.folder.date)
      }
    }
    return dates
  }

  private startFolderSelection(folder: FileFolder): void {
    if (this.folderMenuActions.deleting || this.videoListController.directoryTransitioning) {
      return
    }
    const dates = this.selectableFolderDates()
    if (dates.length === 0) {
      return
    }
    this.videoListController.closeMultipleChoose()
    this.videoListController.directorySelectableFolderDates = dates
    this.videoListController.directoryFolderSelection = new Set(folder.name === '首页' ? [] : [folder.date])
  }

  private closeFolderSelection(): void {
    if (!this.folderMenuActions.deleting) {
      this.videoListController.directoryFolderSelection = undefined
    }
  }

  private restoreKeyboardDirectoryFocus(): void {
    if (!this.libraryKeyboard.directoryNavigation) {
      return
    }
    this.libraryKeyboard.directoryNavigation = false
    const key = this.directoryKey()
    clearTimeout(this.directoryKeyboardTimer)
    this.directoryKeyboardTimer = setTimeout(() => {
      if (!this.directoryAlive || key !== this.directoryKey()) {
        return
      }
      const first = this.directoryEntries[0]
      const fallback =
        first ? first.folder ? `home-directory-folder:${first.folder.date}` : `home-video:${first.video!.date}` :
          'home-directory-header:'
      try {
        this.getUIContext().getFocusController().requestFocus(this.libraryKeyboard.directoryFocus.get(key) ?? fallback)
      } catch (_) {
        // The target may have disappeared before the deferred focus request.
      }
    }, 32)
  }

  private async navigateDirectory(date: string | null): Promise<void> {
    const controller = this.videoListController
    if (!controller.directoryMode || controller.directoryTransitioning || controller.directoryFolderSelection ||
      controller.multipleChooseState === Visibility.Visible ||
      (date === null ? controller.directoryOverview :
        !controller.directoryOverview && controller.folder?.date === date)) {
      return
    }
    if (this.directoryIndexDirty) {
      this.rebuildDirectory()
    }
    const target = date ? this.directoryIndex.folder(date) : undefined
    if (date && !target) {
      return
    }
    if (this.libraryKeyboard.directoryNavigation) {
      this.libraryKeyboard.directoryFocus.set(this.directoryKey(), this.libraryKeyboard.focusId)
    }
    if (this.directoryEntries.length > 0) {
      this.videoListController.directoryOffsets.set(this.directoryKey(),
        Math.abs(this.videoListController.getActiveScroller().currentOffset().yOffset))
    }
    // 返回时由当前目录头部回到父目录卡片；进入时由目标卡片移到头部。
    this.directorySharedFolderDate = date === null || controller.folder?.parent_date === date ?
      controller.folder?.date ?? '' : target?.date ?? ''
    const returning = date === null || controller.folder?.parent_date === date
    const sharedFolder = this.directoryIndex.folder(this.directorySharedFolderDate)
    const sourcePrefix = returning ? 'directory-header' : `directory-card:${this.directorySharedFolderDate}`
    const sourceCover = this.readDirectoryRect(`${sourcePrefix}:cover`)
    const sourceTitle = this.readDirectoryRect(`${sourcePrefix}:title`)
    const sourceInfo = this.readDirectoryRect(`${sourcePrefix}:info`)
    const folderTitleFontSize = this.directoryLayout === ListDisplayMode.LIST_DISPLAY ? 16 : 15
    const folderTitleMaxLines = this.directoryLayout === ListDisplayMode.LIST_DISPLAY ? 2 : 1
    if (sharedFolder && sourceCover && sourceTitle && sourceInfo) {
      this.directoryHero =
        new DirectoryHero(sharedFolder, sourceCover, sourceTitle, returning ? 22 : folderTitleFontSize,
          sourceInfo, returning ? 13 : 12, this.directoryIndex.childFolders(sharedFolder.date).length,
          returning ? 2 : folderTitleMaxLines)
    }
    const sortVersion = ++this.directorySortVersion
    controller.directoryTransitioning = true
    this.onScrollDirectionChange(false)
    // 先提交新目录，不给虚拟列表的复用节点叠加退场或布局动画；仅过渡层执行共享动画。
    this._searchValue = ''
    this.onSearchValueChange('')
    if (target) {
      const context = PathUtils.appContext!
      const directoryIndex = this.directoryIndex
      const videos = await directoryIndex.sortedVideos(target, Preferences.getSortField(context),
        Preferences.getSortAsc(context), Preferences.getPinyinSort(context))
      if (!this.directoryAlive || !controller.directoryMode || sortVersion !== this.directorySortVersion ||
        directoryIndex !== this.directoryIndex) {
        if (sortVersion === this.directorySortVersion) {
          controller.directoryTransitioning = false
        }
        return
      }
      controller.selectDirectoryFolder(target, videos)
      this.onDirectoryFolderChange(target.date)
    }
    controller.directoryOverview = date === null
    this.rebuildDirectory()
    if (this.directoryHero) {
      // 新目录先完成布局及滚动恢复，再量取真实终点；过渡层始终保留起点画面。
      this.directoryHeroTimer = setTimeout(() => {
        this.directoryHeroTimer = undefined
        if (!this.directoryAlive || !controller.directoryMode) {
          return
        }
        const prefix = returning ? `directory-card:${this.directorySharedFolderDate}` : 'directory-header'
        const cover = this.readDirectoryRect(`${prefix}:cover`)
        const title = this.readDirectoryRect(`${prefix}:title`)
        const info = this.readDirectoryRect(`${prefix}:info`)
        const hero = this.directoryHero
        if (!hero || !cover || !title || !info) {
          this.directoryHero = undefined
          controller.directoryTransitioning = false
          this.restoreKeyboardDirectoryFocus()
          return
        }
        hero.prepareMove(cover, info, returning ? 12 : 13)
        this.getUIContext().animateTo({
          curve: curves.springMotion(0.2, 0.9),
          onFinish: () => {
            if (this.directoryAlive && this.directoryHero === hero) {
              // 同一个状态在同一帧显露真实内容、隐藏过渡层，下一帧之后再回收节点。
              this.getUIContext().animateTo({ duration: 0 }, () => {
                hero.contentHidden = false
              })
              this.directoryHeroTimer = setTimeout(() => {
                this.directoryHeroTimer = undefined
                if (this.directoryAlive && this.directoryHero === hero) {
                  this.directoryHero = undefined
                  controller.directoryTransitioning = false
                  this.restoreKeyboardDirectoryFocus()
                }
              }, 32)
            }
          }
        }, () => {
          hero.moveTo(cover, title, returning ? folderTitleFontSize : 22, info, returning ? 12 : 13,
            returning ? folderTitleMaxLines : 2)
        })
      }, 64)
    } else {
      controller.directoryTransitioning = false
      this.restoreKeyboardDirectoryFocus()
    }
  }

  private readDirectoryRect(id: string): DirectoryRect | undefined {
    try {
      const utils = this.getUIContext().getComponentUtils()
      const bounds = utils.getRectangleById(id)
      const root = utils.getRectangleById('directory-motion-root')
      if (bounds.size.width <= 0 || bounds.size.height <= 0) {
        return undefined
      }
      return {
        x: this.getUIContext().px2vp(bounds.windowOffset.x - root.windowOffset.x),
        y: this.getUIContext().px2vp(bounds.windowOffset.y - root.windowOffset.y),
        width: this.getUIContext().px2vp(bounds.size.width),
        height: this.getUIContext().px2vp(bounds.size.height)
      }
    } catch (_) {
      return undefined
    }
  }

  private restoreDirectoryScroll(key: string): void {
    if (this.directoryRestoreTimer !== undefined) {
      clearTimeout(this.directoryRestoreTimer)
    }
    this.directoryRestoreTimer = setTimeout(() => {
      this.directoryRestoreTimer = undefined
      if (!this.directoryAlive || !this.videoListController.directoryMode || key !== this.directoryKey()) {
        return
      }
      this.videoListController.getActiveScroller().scrollTo(
        { xOffset: 0, yOffset: this.videoListController.directoryOffsets.get(key) ?? 0, animation: false })
    }, 32)
  }

  private videoClickEffect(video: VideoMetadata | undefined): ClickEffect | undefined {
    return video ? { level: ClickEffectLevel.LIGHT, scale: 0.9 } : undefined
  }
}
