import MediaLibraryService from '../../utils/MediaLibraryService'
import MediaSortUtil from '../../utils/MediaSortUtil'
import { FULL_ALPHABET } from '../../utils/NameSortUtil'
import { VideoMetadata } from '../../interfaces/VideoMetadataInterface'
import SelectFileUtil from '../../utils/SelectFileUtil'
import { VideoDataSource } from '../../utils/DataUtil'
import ToolsUtil from '../../utils/ToolsUtil'
import DataSyncUtil from '../../utils/DataSyncUtil'
import { Binding, uiMaterial, UIUtils } from '@kit.ArkUI'
import { VideoDetailSheetBuilder } from '../../component/Dialog/VideoDetailDialog'
import Preferences from '../../database/Preferences'
import PrivacySpaceUtil from '../../utils/PrivacySpaceUtil'
import { FileFolder } from '../../interfaces/FileFolderInterface'
import {
  ButtonFancyModifier,
  LightMaterialModifier,
  MenuFancyModifier,
  SymbolGlyphFancyModifier
} from '../../common/AttributeModifierConfig'
import { PathUtils } from '../../utils/PathUtils'
import { EditPasswordDialog } from '../../component/Dialog/EditPasswordDialog'
import NavigationAddress, { PrivacySpaceParams } from '../../common/NavigationCommon'
import { RenameDialog } from '../../component/Dialog/RenameDialog'
import { InfoConfirmDialog } from '../../component/Dialog/InfoConfirmDialog'
import { ImportSelectDialog } from '../../component/Dialog/ImportSelectDialog'
import { ImportProgressBuilder } from '../../component/VideoItemComponent/ImportProgressBuilder'
import VideoCardItem from '../../component/VideoItemComponent/VideoCardItemComponent'
import { CoverLayoutMode, ListDisplayMode } from '../../common/enum/DisplayMode'
import { SortField } from '../../common/enum/SortField'
import ShareUtil from '../../utils/ShareUtil'
import { Privacy, PrivacySecureUtil, SafeHeight, Setting } from '../../utils/ObservedUtil'
import { DELAY_JUMP_TO_PLAYER, NO_BLUR_AMOUNT, PRIVACY_BACKGROUND_BLUR_AMOUNT } from '../../common/Constants'
import VideoOperateUtil from '../../utils/VideoOperateUtil'
import { VideoItemPreviewBuilder } from '../../component/VideoItemComponent/VideoItemPreviewBuilder'
import { HdsNavDestination, HideMode } from '@kit.UIDesignKit'
import { motion } from '@kit.MultimodalAwarenessKit'
import IntellectualGripPostureUtil from '../../utils/IntellectualGripPostureUtil'
import { ScrollBarBuilder } from '../../component/VideoItemComponent/ScrollBarBuilder'
import {
  getVideoListPaddingForIndexer,
  VideoAlphabetIndexerBuilder
} from '../../component/VideoItemComponent/VideoAlphabetIndexerBuilder'
import VideoListItem from '../../component/VideoItemComponent/VideoListItemComponent'
import { VideoListController } from '../../controller/VideoListController'
import { SortMenuBuilder, VIDEO_SORT_MENU_ITEMS } from '../../component/common/SortMenuComponent'

import { PrivacySpaceSettingsBuilder } from '../../component/PrivacySpaceComponent/PrivacySpaceSettingComponent'
import { PrivacyAuthMode } from '../../common/enum/PrivacyAuthMode'
import BiometricAccessUtil from '../../utils/BiometricAccessUtil'
import { userAuth } from '@kit.UserAuthenticationKit'
import { SearchFieldBuilder } from '../../component/VideoItemComponent/SearchComponent'
import { XAnimation } from '../../utils/AnimationUtil'
import DlpAntiPeepUtil from '../../utils/DlpAntiPeepUtil'
import { ConcurrencyManagerUtil, importAndProcessFiles, ProgressInfo } from '../../utils/FileProcessorUtil'
import SubtitleUtil from '../../utils/SubtitleUtil'
import { SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit'
import { salmonLogger } from 'salmonlogger'
import PrivacyBatchDeleteUtil from '../../utils/PrivacyBatchDeleteUtil'
import { MediaBatchProgress, MediaBatchResult } from '../../interfaces/MediaBatchInterface'
import PrivacyFolderUtil, { PrivacyFolderState } from '../../utils/PrivacyFolderUtil'
import FolderHierarchy from '../../utils/FolderHierarchy'
import FolderDirectory, { DirectoryEntry } from '../../utils/FolderDirectory'
import {
  DirectoryFolderBadge,
  DirectoryFolderCoverImages
} from '../../component/VideoItemComponent/DirectoryFolderCover'
import { AddFileFolderNameDialog } from '../../component/Dialog/AddFileFolderNameDialog'
import { FolderPickerDialog } from '../../component/Dialog/FolderPickerDialog'
import { MaterialCapability } from '../../common/MaterialCapability'
import {
  LIBRARY_CARD_RADIUS,
  LIBRARY_PAGE_GUTTER,
  LibraryEmptyState,
  libraryTitleBar
} from '../../component/common/LibraryPageComponents'
import {
  DIRECTORY_BAR_HEIGHT,
  DirectoryBarItem,
  DirectoryBreadcrumb,
  DirectoryFolderTab,
  DirectoryViewSwitch
} from '../../component/common/DirectoryBar'

const TAG = 'PrivacySpace'
const SEARCH_ROW_HEIGHT = 56
const DIRECTORY_TOOLBAR_GAP = 4
const ALL_VIDEOS_TOP_MARGIN = 12

interface PrivacyAuthOption {
  mode: PrivacyAuthMode
  label: Resource
}

@ComponentV2
export struct PrivacySpace { // 隐私空间页
  @Param @Require homeVideoListController: VideoListController
  @Local privacyState: PrivacySecureUtil = Privacy
  @Local videoDataSource: VideoDataSource = new VideoDataSource([])
  @Local video_meta_data_encryption: VideoMetadata[] = []
  @Local allVideos: VideoMetadata[] = [] // 保存完整数据用于搜索
  @Local privateFolders: FileFolder[] = []
  @Local childFolders: FileFolder[] = []
  @Local folderPath: FileFolder[] = []
  @Local currentFolderDate: string = ''
  @Local currentFolderVideoCount: number = 0
  @Local folderWorking: boolean = false
  @Local folderDataReady: boolean = true
  @Local list_line: number = 1
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack()
  @Local totalItems: number = 0
  @Local processedItems: number = 0
  @Local loading: boolean = false
  @Local currentFileName: string = '' // 当前处理的文件名
  @Local failedCount: number = 0 // 失败文件数
  @Local currentStage: 'extracting' | 'cover' | 'saving' = 'extracting' // 当前处理阶段
  @Local searchValue: string = ''
  editMetadataDialogController: CustomDialogController = new CustomDialogController({
    builder: RenameDialog({
      title: $r('app.string.rename'),
      renameTarget: 'video',
      preserveExtension: true,
      onConfirm: (title: string) => {
        const editingVideo = DataSyncUtil.editingVideo
        if (!editingVideo) {
          return
        }
        const latestVideos = Preferences.getVideoMetaDataEncryption(PathUtils.appContext!)
        // 搜索结果下标不等于完整记录下标，使用稳定 ID 在最新完整列表中定位。
        const targetIndex = MediaLibraryService.getItemIndex(latestVideos, editingVideo)
        if (targetIndex === -1) {
          return
        }
        if (latestVideos.some((v, index) => index !== targetIndex && v.title === title)) {
          return
        }
        // 只修改名称，保留播放记忆、字幕、外挂音频等全部已有字段。
        const updatedVideo = latestVideos[targetIndex]
        updatedVideo.title = title
        DataSyncUtil.editingVideo = updatedVideo
        Preferences.saveVideoMetaDataEncryption(PathUtils.appContext!, latestVideos)
        this.allVideos = [...latestVideos]
        this.searchValue = ''
        this.applySearch()
      },
    }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK
    }) : undefined
  })
  @Local is_edit: boolean = false
  @Local currentSortField: SortField | '' = ''
  @Local currentSortAsc: boolean = true
  @Local pinyinSort: boolean = true
  @Local activeAlphabet: string[] = []
  @Local indexerSelected: number = 0
  @Local passwd: string = 'passwd'
  editPasswdDialogController: CustomDialogController = new CustomDialogController({
    builder: EditPasswordDialog({
      confirm: (passwd: string | undefined) => {
        if (!passwd || passwd.trim() == '') {
          return
        }
        this.passwd = passwd
        ToolsUtil.savePwd(PathUtils.appContext!, passwd)
        ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.set_passwd_tip').id),
          ToolsUtil.TOAST_LONG_MS)
      },
    }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK
    }) : undefined
  })
  @Local delMultipleList: VideoMetadata[] = []
  @Local multipleChooseState: Visibility = Visibility.None
  @Local batchWorking: boolean = false
  @Local batchStopping: boolean = false
  @Provider('videoListController') privacyVideoListController: VideoListController =
    new VideoListController()
  @Local isPresent: boolean = false
  importSelectDialog: CustomDialogController = new CustomDialogController({
    builder: ImportSelectDialog({
      onImportVideo: async () => {
        this.isPresent = false
        const target = this.currentFolder ?? null
        await this.toMetaData(await SelectFileUtil.selectFromFileManager("video"), target)
      },
      onImportAlbum: async () => {
        this.isPresent = false
        const target = this.currentFolder ?? null
        await this.toMetaData(await SelectFileUtil.selectFromFileManager("album"), target)
      },
      onImportMusic: async () => {
        this.isPresent = false
        const target = this.currentFolder ?? null
        await this.toMetaData(await SelectFileUtil.selectFromFileManager("audio"), target)
      }
    }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK
    }) : undefined
  })
  @Local privacyAuthOptions: PrivacyAuthOption[] = []
  @Local privacyAuthSelected: number = 0
  searchController: SearchController = new SearchController()
  @Local showDetailSheet: boolean = false
  @Local detailMetadata: VideoMetadata | undefined = undefined
  @Local HoldingHand: motion.HoldingHandStatus | null = null
  batchDeleteConfirmDialog: CustomDialogController = new CustomDialogController({
    builder: InfoConfirmDialog({
      textInfo: $r('app.string.delete_selected_videos_permanent'),
      confirm: async () => {
        await this.batchDeleteItems()
      }
    }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK
    }) : undefined
  })
  private folderState: PrivacyFolderState = PrivacyFolderUtil.empty()
  private folderDialog: CustomDialogController | undefined = undefined
  private batchCancelled: boolean = false
  private pageActive: boolean = false
  private pendingBatchDeleteDates: string[] = []
  private knockFilesMonitorRegistered: boolean = false
  private pendingDeleteItem: VideoMetadata | null = null
  deleteConfirmDialog: CustomDialogController = new CustomDialogController({
    builder: InfoConfirmDialog({
      textInfo: $r('app.string.delete_video_confirm'),
      confirm: () => {
        if (this.pendingDeleteItem) {
          this.deleteItem(this.pendingDeleteItem.date, this.pendingDeleteItem.title)
        }
      }
    }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK
    }) : undefined
  })
  private directoryScroller: Scroller = new Scroller()
  private listScroller: ListScroller = new ListScroller()
  private waterFlowScroller: ListScroller = new ListScroller()
  private searchSortVersion: number = 0

  @Computed
  get directoryBreadcrumbItems(): DirectoryBarItem[] {
    const items: DirectoryBarItem[] = [
      { id: '', title: $r('app.string.root_folder'), count: this.currentFolderVideoCount }
    ]
    this.folderPath.forEach((folder: FileFolder) => {
      items.push({
        id: folder.date,
        title: folder.name,
        count: folder.video_list.length,
        menu: (_response: ResponseType) => this.FolderMenuBuilder(folder)
      })
    })
    return items
  }

  @Computed
  get directoryMode(): boolean {
    return this.homeVideoListController.directoryMode && this.folderDataReady
  }

  @Computed
  get useWaterFlow(): boolean {
    return Setting.listDisplayMode === ListDisplayMode.CARD_DISPLAY ||
      (!this.directoryMode && Setting.listDisplayMode === ListDisplayMode.GRID_DISPLAY)
  }

  @Computed
  get directoryIndex(): FolderDirectory {
    return FolderDirectory.forLibrary(this.privateFolders)
  }

  @Computed
  get directoryEntries(): DirectoryEntry[] {
    return [
      ...(this.directoryMode ? this.childFolders.map(folder => new DirectoryEntry(folder)) : []),
      ...this.videoDataSource.data.map(video => new DirectoryEntry(undefined, video))
    ]
  }

  @Computed
  get currentFolder(): FileFolder | undefined {
    return this.directoryMode ? this.directoryIndex.folder(this.currentFolderDate) : undefined
  }

  private get showAlphabetIndexer(): boolean {
    return this.currentSortField === SortField.NAME && this.pinyinSort && this.activeAlphabet.length > 0
  }

  private get indexerOnLeft(): boolean {
    return IntellectualGripPostureUtil.isLeftHoldHand(this.HoldingHand)
  }

  @Builder
  FolderMenuBuilder(folder: FileFolder) {
    Menu() {
      MenuItem({ content: $r('app.string.rename') }).onClick(() => this.renameFolder(folder))
      MenuItem({ content: $r('app.string.move_folder') }).onClick(() => this.moveFolder(folder))
      MenuItem({ content: $r('app.string.delete') }).onClick(() => this.removeFolder(folder))
    }
    .attributeModifier(new MenuFancyModifier())
    .enabled(!this.batchWorking && !this.loading && !this.folderWorking && this.folderDataReady)
  }

  @Builder
  PrivacySpaceSettingBuilder() {
    PrivacySpaceSettingsBuilder(
      UIUtils.makeBinding<ResourceStr[]>(() => this.privacyAuthOptions.map(option => option.label)),
      UIUtils.makeBinding<number>(() => this.privacyAuthSelected),
      (index: number) => this.changePrivacyAuthMode(index),
      () => {
        this.isPresent = false
        this.editPasswdDialogController.open()
      },
      () => {
        this.isPresent = false
        this.pathStack.pushPathByName(NavigationAddress.PRIVACY_ERROR_LIST, true)
      })
  }

  @Builder
  SearchBuilder() {
    Row({ space: 15 }) {
      SearchFieldBuilder({
        controller: this.searchController,
        searchValue: UIUtils.makeBinding<string>(() => this.searchValue, (v: string) => {
          this.searchValue = v
        }),
        onChange: () => {
          this.applySearch()
        },
        onEditChange: (isEditing: boolean) => {
          XAnimation.runWithAnimation(() => {
            this.is_edit = isEditing
          })
        }
      })

      if (!this.is_edit) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.text_and_arrow_down'))
            .attributeModifier(new SymbolGlyphFancyModifier(25, '', ''))
        }
        .attributeModifier(new ButtonFancyModifier(40, 40))
        .enabled(!this.batchWorking && !this.loading)
        .transition(XAnimation.getAnimation('right', 0, false))
        .bindMenu(SortMenuBuilder({
          currentSortField: this.currentSortField,
          currentSortAsc: this.currentSortAsc,
          pinyinSort: this.pinyinSort,
          pinyinSortField: SortField.NAME,
          items: VIDEO_SORT_MENU_ITEMS,
          onSort: (field: SortField, defaultAsc: boolean): void => this.handleSort(field, defaultAsc),
          onPinyinSortChange: (value: boolean): void => this.handlePinyinSortChange(value)
        }), {
          showInSubWindow: false, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
            style: uiMaterial.ImmersiveStyle.THICK
          }) : undefined
        })
        .attributeModifier(new LightMaterialModifier())

        if (this.multipleChooseState === Visibility.Visible) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.checkmark_square_on_square'))
              .attributeModifier(new SymbolGlyphFancyModifier(25, '', ''))
          }
          .attributeModifier(new ButtonFancyModifier(40, 40))
          .transition(XAnimation.getAnimation('right', 0, false))
          .bindMenu(this.SelectItemMenuBuilder, {
            showInSubWindow: false, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
              style: uiMaterial.ImmersiveStyle.THICK
            }) : undefined
          })
          .attributeModifier(new LightMaterialModifier())
        }
      }
    }
    .width('100%')
    .height(SEARCH_ROW_HEIGHT)
    .padding({ left: LIBRARY_PAGE_GUTTER, right: LIBRARY_PAGE_GUTTER })
    .justifyContent(FlexAlign.Start)
    .reverse(IntellectualGripPostureUtil.isLeftHoldHand(this.HoldingHand))
    .animation({ duration: 300, curve: Curve.Ease })
  }

  @Builder
  SelectItemMenuBuilder() {
    Menu() {
      MenuItem({ content: $r('app.string.privacy_selected_count', this.delMultipleList.length) })
        .enabled(false)
      MenuItem({ content: $r('app.string.cancel') })
        .enabled(!this.batchWorking)
        .onClick(() => {
          this.closeMultipleChoose()
        })
      MenuItem({
        content: this.areAllVisibleSelected() ? $r('app.string.deselect_all') : $r('app.string.select_all')
      })
        .enabled(!this.batchWorking && !this.loading)
        .onClick(() => {
          this.toggleSelectAll()
        })
      MenuItem({ content: $r('app.string.delete_selected') })
        .enabled(this.delMultipleList.length > 0 && !this.batchWorking && !this.loading)
        .onClick(() => {
          this.confirmBatchDelete()
        })
      MenuItem({ content: $r('app.string.move_to_folder') })
        .enabled(this.delMultipleList.length > 0 && !this.batchWorking && !this.loading &&
          !this.folderWorking && this.folderDataReady)
        .onClick(() => this.chooseMoveTarget(this.delMultipleList.map(item => item.date)))
      MenuItem({
        content: $r('app.string.privacy_export_selected')
      })
        .enabled(this.delMultipleList.length > 0 && !this.batchWorking && !this.loading)
        .onClick(async () => {
          await this.batchExportItems()
        })
    }.attributeModifier(new MenuFancyModifier())
  }

  @Builder
  MenuBuilder(item: VideoMetadata | undefined) {
    Menu() {
      MenuItem({
        content: VideoOperateUtil.getPlayerName(Setting.defaultPlayerEngine, true)
      })
        .onClick(() => {
          setTimeout(async () => { //延迟跳转，确保弹窗关闭，防止系统误识别为子窗口导致播放器异常
            await this.clickItem(item, true)
          }, DELAY_JUMP_TO_PLAYER)
        })
      MenuItem({
        content: $r('app.string.short_video_mode')
      })
        .onClick(() => {
          setTimeout(async () => {
            if (item) {
              await ToolsUtil.routerToShortVideo(this.pathStack, item, this.video_meta_data_encryption)
            }
          }, DELAY_JUMP_TO_PLAYER)
        })
      MenuItem({
        content: $r('app.string.menu_detail')
      })
        .onClick(() => {
          this.detailMetadata = item
          this.showDetailSheet = true
        })
      MenuItem({
        content: $r('app.string.delete')
      })
        .onClick(() => {
          if (this.multipleChooseState === Visibility.Visible) {
            const isSelected = this.delMultipleList.some(v => v.date === item?.date)
            if (!isSelected) {
              this.delMultipleList = [...this.delMultipleList, item!]
            }
            this.confirmBatchDelete()
          } else {
            this.pendingDeleteItem = item!
            this.deleteConfirmDialog.open()
          }
        })
      MenuItem({
        content: this.multipleChooseState === Visibility.Visible ? $r('app.string.multi_select_off') :
          $r('app.string.multiple_choice')
      })
        .onClick(() => {
          XAnimation.runWithAnimation(() => {
            this.multipleChooseState =
              this.multipleChooseState === Visibility.None ? Visibility.Visible : Visibility.None
          })
          this.delMultipleList = this.multipleChooseState === Visibility.Visible && item ? [item] : []
        })
      MenuItem({
        content: $r('app.string.rename')
      })
        .onClick(() => {
          DataSyncUtil.editingVideo = item
          this.editMetadataDialogController.open()
        })
      MenuItem({ content: $r('app.string.move_to_folder') })
        .enabled(this.folderDataReady)
        .onClick(() => {
          if (item) {
            this.chooseMoveTarget(this.multipleChooseState === Visibility.Visible ?
              Array.from(new Set([...this.delMultipleList.map(video => video.date), item.date])) : [item.date])
          }
        })
      MenuItem({
        content: $r('app.string.export')
      })
        .onClick(async () => {
          await SelectFileUtil.exportFile(item!.uri, item!.title, item!.format, PathUtils.appContext!)
        })
      MenuItem({
        content: $r('app.string.import_or_delete_subtitle')
      })
        .onClick(async () => {
          await SubtitleUtil.importOrDeleteSubtitleProcess(item!)
          const targetIndex = MediaLibraryService.getItemIndex(this.allVideos, item!)
          if (targetIndex !== -1) {
            this.allVideos[targetIndex] = item!
            const displayIndex = MediaLibraryService.getItemIndex(this.video_meta_data_encryption, item!)
            if (displayIndex !== -1) {
              this.video_meta_data_encryption[displayIndex] = item!
              this.videoDataSource.updateItem(displayIndex, item!)
            }
            Preferences.saveVideoMetaDataEncryption(PathUtils.appContext!, this.allVideos)
          }
        })
      MenuItem({
        content: $r('app.string.share')
      })
        .onClick(async () => {
          await ShareUtil.shareVideo(item!.uri, item!.title)
        })
    }.attributeModifier(new MenuFancyModifier())
    .enabled(!this.batchWorking && !this.loading && !this.folderWorking)
  }

  async toMetaData(fileList: string[], fileFolder?: FileFolder | null) {
    if (this.batchWorking || this.loading || this.folderWorking || !this.pageActive) {
      return
    }
    // 导入始终使用完整记录，不能把搜索视图作为可持久化的数据源。
    const importVideos = Preferences.getVideoMetaDataEncryption(PathUtils.appContext!)
    await importAndProcessFiles(
      fileList,
      importVideos,
      (info: ProgressInfo) => {
        this.processedItems = info.current
        this.currentFileName = info.fileName
        this.currentStage = info.stage
        this.failedCount = info.failedCount
      },
      (loading: boolean) => {
        this.loading = loading
      },
      (totalItems: number) => {
        this.totalItems = totalItems
      },
      fileFolder === undefined ? this.currentFolder : fileFolder ?? undefined,
      () => {
        if (this.pageActive) {
          this.refreshLibrary()
        }
      }
    )
  }

  @Monitor('multipleChooseState')
  onMultipleChooseStateChanged() {
    this.privacyVideoListController.multipleChooseState = this.multipleChooseState
  }

  @Monitor('directoryMode')
  onDirectoryModeChanged(): void {
    if (this.pageActive) {
      this.closeMultipleChoose()
      void this.applySearch()
      this.scrollToDirectoryStart()
    }
  }

  onKnockFilesReceived(_mon: IMonitor): void {
    if (this.pageActive) {
      this.refreshLibrary()
    }
  }

  async aboutToAppear(): Promise<void> {
    this.pageActive = true
    this.registerKnockFilesMonitor()
    PrivacySpaceUtil.setPrivacyMode(true)
    // 只有当 AI隐私防窥 开关开启时才检查并引导用户设置
    if (Setting.enableAiPrivacyAntiPeep) {
      DlpAntiPeepUtil.checkDlpAntiPeepStatus()
    }
    const savedField = Preferences.getSortField(PathUtils.appContext!)
    if (savedField === SortField.NAME || savedField === SortField.DATETIME || savedField === SortField.TIME ||
      savedField === SortField.RECENT_PLAY) {
      this.currentSortField = savedField as SortField
    }
    this.currentSortAsc = Preferences.getSortAsc(PathUtils.appContext!)
    this.pinyinSort = Preferences.getPinyinSort(PathUtils.appContext!)
    this.refreshLibrary()
  }

  aboutToDisappear(): void {
    this.pageActive = false
    this.searchSortVersion++
    this.batchCancelled = true
    this.unregisterKnockFilesMonitor()
    this.folderDialog?.close()
    this.folderDialog = undefined
  }

  async clickItem(item: VideoMetadata | undefined, reverse: boolean = false) {
    if (this.batchWorking || this.loading || this.folderWorking) {
      return
    }
    if (this.searchValue) {
      setTimeout(() => {
        AppStorage.setOrCreate('searchValue', this.searchValue)
        this.searchValue = ''
      }, 500)
    }
    await SelectFileUtil.isFileExist(item?.uri!, true) ?
      ToolsUtil.routerWhere(this.pathStack, item!,
        this.video_meta_data_encryption, reverse) :
      await this.deleteItem(item!.date, item!.title)
  }

  async deleteItem(date: string, _title: string) {
    // 与批量删除共用稳定 ID、最新全量数据及并发锁，不使用当前文件夹的显示下标。
    await this.runBatchOperation('delete', [date])
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  build() {
    HdsNavDestination() {
      Column() {
        if (this.batchWorking) {
          ImportProgressBuilder({
            processedItems: this.processedItems,
            totalItems: this.totalItems,
            currentFileName: this.currentFileName,
            currentStage: 'saving',
            failedCount: this.failedCount
          })
          Button($r('app.string.cancel'))
            .enabled(!this.batchStopping)
            .margin({ top: 8, bottom: 12 })
            .onClick(() => {
              this.batchStopping = true
              this.batchCancelled = true
            })
        }
        if (this.loading) {

          ImportProgressBuilder({
            processedItems: this.processedItems,
            totalItems: this.totalItems,
            currentFileName: this.currentFileName,
            currentStage: this.currentStage,
            failedCount: this.failedCount
          })
        }
        if (this.directoryMode) {
          this.DirectoryHeaderBuilder()
        }
        if (this.directoryEntries.length === 0 && !this.loading) {
          LibraryEmptyState({
            title: this.searchValue.trim() ?
              (this.directoryMode ? $r('app.string.directory_search_empty') : $r('app.string.no_matching_video')) :
              (this.directoryMode ? $r('app.string.directory_empty') : $r('app.string.nothing')),
            description: this.searchValue.trim() ? undefined : $r('app.string.privacy_space_info')
          })
        } else {
          Stack({ alignContent: this.indexerOnLeft ? Alignment.TopStart : Alignment.TopEnd }) {
            Row() {
              if (this.useWaterFlow) {
                WaterFlow({ scroller: this.waterFlowScroller, layoutMode: WaterFlowLayoutMode.SLIDING_WINDOW }) {
                  Repeat<DirectoryEntry>(this.directoryEntries)
                    .each((entry: RepeatItem<DirectoryEntry>) => this.DirectoryFlowItem(entry))
                    .template('folder', (entry: RepeatItem<DirectoryEntry>) => this.DirectoryFlowItem(entry))
                    .template('video', (entry: RepeatItem<DirectoryEntry>) => this.DirectoryFlowItem(entry))
                    .templateId((entry: DirectoryEntry) => entry.folder ? 'folder' : 'video')
                    .key((entry: DirectoryEntry) => entry.key)
                    .virtualScroll()
                }
                .clip(false)
                .columnsTemplate('1fr '.repeat(this.list_line).trim())
                .columnsGap(LIBRARY_PAGE_GUTTER)
                .rowsGap(LIBRARY_PAGE_GUTTER)
                .contentEndOffset(SafeHeight.bottomSafeHeight)
                .padding(getVideoListPaddingForIndexer(this.showAlphabetIndexer, this.indexerOnLeft))
                .scrollBar(BarState.Off)
                .edgeEffect(EdgeEffect.Spring)
                .height('100%')
                .layoutWeight(1)
                .onScrollIndex((first: number) => this.updateIndexerOnScroll(first))
              } else {
                List({ scroller: this.listScroller, space: LIBRARY_PAGE_GUTTER }) {
                  Repeat<DirectoryEntry>(this.directoryEntries)
                    .each((entry: RepeatItem<DirectoryEntry>) => this.DirectoryListItem(entry))
                    .template('folder', (entry: RepeatItem<DirectoryEntry>) => this.DirectoryListItem(entry))
                    .template('video', (entry: RepeatItem<DirectoryEntry>) => this.DirectoryListItem(entry))
                    .templateId((entry: DirectoryEntry) => entry.folder ? 'folder' : 'video')
                    .key((entry: DirectoryEntry) => entry.key)
                    .virtualScroll()
                }
                .clip(false)
                .lanes(this.list_line, LIBRARY_PAGE_GUTTER)
                .width('100%')
                .height('100%')
                .padding(getVideoListPaddingForIndexer(this.showAlphabetIndexer, this.indexerOnLeft))
                .contentEndOffset(SafeHeight.bottomSafeHeight)
                .scrollBar(BarState.Off)
                .edgeEffect(EdgeEffect.Spring)
                .layoutWeight(1)
                .onScrollIndex((first: number) => this.updateIndexerOnScroll(first))
              }

              if (this.showAlphabetIndexer) {
                VideoAlphabetIndexerBuilder({
                  letters: this.activeAlphabet,
                  selected: this.indexerSelected,
                  alignLeft: this.indexerOnLeft,
                  onSelect: (index: number) => this.scrollToLetter(this.activeAlphabet[index])
                })
              }
            }
            .width('100%')
            .height('100%')
            .alignItems(VerticalAlign.Top)
            .reverse(this.indexerOnLeft)

            if (this.currentSortField !== SortField.NAME || !this.pinyinSort) {
              ScrollBarBuilder({
                videoListController: this.activeDirectoryScroller(),
                fileFolderLength: 0
              })
            }
          }
          .animation({ duration: 300, curve: Curve.Ease })
          .layoutWeight(1)
          .width('100%')
        }
      }
      .width('100%')
      .height('100%')
      .enabled(!this.folderWorking)
      .onAreaChange(async (_oldValue: Area, newValue: Area) => {
        const width = Number(newValue.width)
        const base = Math.floor(width / 500)
        this.list_line = Math.min(Setting.listDisplayMode === ListDisplayMode.LIST_DISPLAY ? base + 1 : base + 2,
          Setting.maxListLine)
      })
      .bindSheet(this.isPresent, this.PrivacySpaceSettingBuilder, {
        detents: [SheetSize.FIT_CONTENT],
        preferType: SheetType.CENTER,
        enableOutsideInteractive: false,
        dragBar: true,
        showClose: true,
        title: { title: $r('app.string.privacy_space_settings') },
        onWillDismiss: () => {
          this.isPresent = false
        },
        systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.ULTRA_THICK,
        }) : undefined
      })
    }
    .onWillDisappear(() => {
      this.pageActive = false
      this.searchSortVersion++
      IntellectualGripPostureUtil.destroyHoldingHandStatus(this.holdingHandCallback)
      PrivacySpaceUtil.closePrivacyMode()
    })
    .onShown(() => {
      this.pageActive = true
      PrivacySpaceUtil.setPrivacyMode(true)
      this.refreshLibrary()
      if (DataSyncUtil.lastPlayVideoIndex >= 0) {
        const leadingFolders = this.directoryMode ? this.childFolders.length : 0
        this.activeDirectoryScroller().scrollToIndex(leadingFolders + DataSyncUtil.lastPlayVideoIndex)
        DataSyncUtil.lastPlayVideoIndex = -1
      }
      const value: string | undefined = AppStorage.get('searchValue')
      if (value) {
        this.searchValue = value
        AppStorage.set('searchValue', '')
        this.applySearch()
      }
    })
    .titleBar(libraryTitleBar({
      title: {
        mainTitle: $r('app.string.privacy_space'),
      },
      menu: {
        value: [{
          content: {
            label: '',
            icon: $r('sys.symbol.plus'),
            isEnabled: !this.batchWorking && !this.loading && !this.folderWorking,
            action: () => {
              this.importSelectDialog.open()
            }
          }
        }, {
          content: {
            label: $r('app.string.new_folder'),
            icon: $r('sys.symbol.folder_badge_plus'),
            isEnabled: !this.batchWorking && !this.loading && !this.folderWorking && this.folderDataReady,
            action: () => {
              this.createFolder()
            }
          }
        }, {
          content: {
            label: '',
            icon: $r('sys.symbol.gearshape'),
            isEnabled: true,
            action: () => {
              this.openPrivacySettings()
            }
          }
        }]
      },
      bottomBuilder: {
        height: SEARCH_ROW_HEIGHT + DIRECTORY_TOOLBAR_GAP + DIRECTORY_BAR_HEIGHT,
        builder: (): void => this.DirectoryToolbar()
      },
    }))
    .backgroundColor($r('app.color.start_window_background'))
    .backgroundImage(
      Setting.backgroundDropBlur > 0 && Setting.backgroundBlurImageSrc.length > 0 ? Setting.backgroundBlurImageSrc :
        Setting.backgroundImageSrc, ImageRepeat.NoRepeat)
    .backgroundImageSize(ImageSize.Cover)
    .backgroundImagePosition(Alignment.Center)
    .onBackPressed(() => {
      if (this.folderWorking) {
        return true
      }
      if (this.batchWorking) {
        this.batchStopping = true
        this.batchCancelled = true
        return true
      }
      if (this.multipleChooseState === Visibility.Visible) {
        this.closeMultipleChoose()
        return true
      }
      if (this.searchValue.length > 0) {
        this.searchValue = ''
        this.applySearch()
        return true
      }
      if (this.directoryMode && this.currentFolderDate !== '') {
        this.openParentFolder()
        return true
      }
      return false
    })
    .bindToScrollable([this.listScroller, this.waterFlowScroller])
    .blur(Privacy.isPrivacyBackground ? PRIVACY_BACKGROUND_BLUR_AMOUNT : NO_BLUR_AMOUNT)
    .onReady(() => {
      const privacySpaceParams =
        this.pathStack.getParamByName(NavigationAddress.PRIVACY_SPACE)[0] as PrivacySpaceParams
      if (privacySpaceParams?.needGotoSetting) {
        this.openPrivacySettings()
      }
      IntellectualGripPostureUtil.createHoldingHandStatus(this.holdingHandCallback)
    })
    .dynamicHideTitleBar({
      hideTitleArea: false,
      hideBottomBuilder: true,
      hideStatusBar: false,
      mode: HideMode.SCROLL_UP_TO_BLEND_SCROLL_UP
    })
    .hideBackButton(false)
    .bindSheet(this.showDetailSheet, this.DetailSheetBuilder, {
      detents: [SheetSize.LARGE],
      showClose: true,
      onWillDismiss: () => {
        this.showDetailSheet = false
      },
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK,
      }) : undefined
    })
  }

  @Builder
  DetailSheetBuilder() {
    VideoDetailSheetBuilder(this.detailMetadata)
  }

  @Monitor('directoryEntries', 'currentSortField', 'currentSortAsc', 'pinyinSort')
  onVideoListChanged() {
    if (this.currentSortField === SortField.NAME && this.pinyinSort) {
      this.updateActiveAlphabet()
    } else {
      this.activeAlphabet = []
    }
  }

  private holdingHandCallback: Callback<motion.HoldingHandStatus> = (status: motion.HoldingHandStatus): void => {
    this.HoldingHand = status
  }

  @Builder
  private FolderCover(folder: Binding<FileFolder>, width: Length, height: Length) {
    Stack({ alignContent: Alignment.BottomEnd }) {
      DirectoryFolderCoverImages(UIUtils.makeBinding<string[]>(() => this.directoryIndex.coverDates(folder.value.date)))
      DirectoryFolderBadge()
    }
    .width(width)
    .height(height)
    .backgroundColor($r('app.color.search_component_blur'))
    .borderRadius(LIBRARY_CARD_RADIUS)
    .clip(true)
  }

  @Builder
  private FolderLabels(title: Binding<ResourceStr>, count: Binding<Resource>, header: boolean, list: boolean) {
    Column({ space: list ? 8 : 6 }) {
      Text(title.value)
        .fontSize(header ? 22 : (list ? 16 : 15))
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_color'))
        .width('100%')
        .maxLines(header || list ? 2 : 1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(count.value)
        .fontSize(header ? 13 : 12)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')
        .maxLines(header || list ? 2 : 1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }.alignItems(HorizontalAlign.Start)
  }

  @Builder
  private DirectoryHeaderBuilder() {
    Row({ space: 14 }) {
      Repeat<FileFolder>(this.currentFolder ? [this.currentFolder] : [])
        .each((folder: RepeatItem<FileFolder>) => {
          this.FolderCover(UIUtils.makeBinding<FileFolder>(() => folder.item), 72, 72)
        })
        .key((folder: FileFolder) => folder.date)
      Column() {
        this.FolderLabels(UIUtils.makeBinding<ResourceStr>(() => this.currentFolder?.name ??
          $r('app.string.root_folder')),
          UIUtils.makeBinding<Resource>(() => $r('app.string.directory_item_count', this.currentFolderVideoCount,
            this.directoryIndex.childFolders(this.currentFolder?.date ?? null).length)), true, false)
      }.layoutWeight(1)
    }
    .width('100%')
    .height(88)
    .padding({ left: LIBRARY_PAGE_GUTTER, right: LIBRARY_PAGE_GUTTER, bottom: LIBRARY_PAGE_GUTTER })
    .onClick(() => this.openParentFolder())
  }

  @Builder
  private DirectoryFolderEntry(folder: Binding<FileFolder>) {
    if (Setting.listDisplayMode === ListDisplayMode.LIST_DISPLAY) {
      Row({ space: 16 }) {
        this.FolderCover(folder, Setting.coverLayout === CoverLayoutMode.VERTICAL_PLATE ? 85 : 110, 110)
        Column() {
          this.FolderLabels(UIUtils.makeBinding<ResourceStr>(() => folder.value.name),
            UIUtils.makeBinding<Resource>(() => $r('app.string.directory_item_count', folder.value.video_list.length,
              this.directoryIndex.childFolders(folder.value.date).length)), false, true)
        }.layoutWeight(1)
      }.width('100%')
      .backdropBlur(Setting.listItemBackgroundBlur ? 150 : 0)
      .borderRadius(LIBRARY_CARD_RADIUS)
    } else {
      Column({ space: 6 }) {
        this.FolderCover(folder, '100%', Setting.listDisplayMode === ListDisplayMode.GRID_DISPLAY ? 100 : 200)
        Column() {
          this.FolderLabels(UIUtils.makeBinding<ResourceStr>(() => folder.value.name),
            UIUtils.makeBinding<Resource>(() => $r('app.string.directory_item_count', folder.value.video_list.length,
              this.directoryIndex.childFolders(folder.value.date).length)), false, false)
        }.width('100%').padding({ left: 5 })
      }
      .width('100%')
      .padding({ bottom: 12 })
      .backdropBlur(Setting.listItemBackgroundBlur ? 150 : 0)
      .borderRadius(LIBRARY_CARD_RADIUS)
    }
  }

  @Builder
  private DirectoryEntryContent(entry: RepeatItem<DirectoryEntry>) {
    if (entry.item.folder) {
      this.DirectoryFolderEntry(UIUtils.makeBinding<FileFolder>(() => entry.item.folder!))
    } else if (entry.item.video) {
      if (Setting.listDisplayMode === ListDisplayMode.LIST_DISPLAY) {
        VideoListItem({
          item: entry.item.video,
          delMultipleList: this.delMultipleList
        })
      } else {
        VideoCardItem({
          item: entry.item.video,
          delMultipleList: this.delMultipleList
        }).width('100%')
      }
    }
  }

  @Builder
  private DirectoryEntryMenu(entry: DirectoryEntry) {
    if (entry.folder) {
      this.FolderMenuBuilder(entry.folder)
    } else {
      this.MenuBuilder(entry.video)
    }
  }

  @Builder
  private VideoPreviewBuilder(video: VideoMetadata) {
    VideoItemPreviewBuilder(video)
  }

  private directoryMenuOptions(entry: DirectoryEntry): ContextMenuOptions {
    const video = entry.video
    return {
      preview: video ? () => this.VideoPreviewBuilder(video) : undefined,
      previewAnimationOptions: video ? { scale: [1.0, 0.95], hoverScale: [1.0, 1.2] } : undefined,
      layoutRegionMargin: {
        left: 16,
        right: 16,
        top: 16,
        bottom: 4
      },
      hapticFeedbackMode: HapticFeedbackMode.ENABLED,
      mask: video !== undefined,
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK
      }) : undefined
    }
  }

  @Builder
  private DirectoryListItem(entry: RepeatItem<DirectoryEntry>) {
    ListItem() {
      this.DirectoryEntryContent(entry)
    }
    .width('100%')
    .height('auto')
    .borderRadius(LIBRARY_CARD_RADIUS)
    .margin({ top: this.firstRowMargin(entry.index) })
    .backgroundColor(this.directoryItemBackground())
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
    .onClick(() => this.activateDirectoryEntry(entry.item))
    .bindContextMenu(this.DirectoryEntryMenu(entry.item), ResponseType.LongPress, this.directoryMenuOptions(entry.item))
    .bindContextMenu(this.DirectoryEntryMenu(entry.item), ResponseType.RightClick,
      this.directoryMenuOptions(entry.item))
  }

  @Builder
  private DirectoryFlowItem(entry: RepeatItem<DirectoryEntry>) {
    FlowItem() {
      this.DirectoryEntryContent(entry)
    }
    .width('100%')
    .borderRadius(LIBRARY_CARD_RADIUS)
    .margin({ top: this.firstRowMargin(entry.index) })
    .backgroundColor(this.directoryItemBackground())
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
    .onClick(() => this.activateDirectoryEntry(entry.item))
    .bindContextMenu(this.DirectoryEntryMenu(entry.item), ResponseType.LongPress, this.directoryMenuOptions(entry.item))
    .bindContextMenu(this.DirectoryEntryMenu(entry.item), ResponseType.RightClick,
      this.directoryMenuOptions(entry.item))
  }

  private firstRowMargin(index: number): number {
    return !this.directoryMode && index < this.list_line ? ALL_VIDEOS_TOP_MARGIN : 0
  }

  private directoryItemBackground(): ResourceColor | undefined {
    return Setting.listItemBackgroundBlur ? undefined :
      (Setting.backgroundImageSrc.length > 0 ? $r('app.color.start_window_background_blur') :
        $r('app.color.start_window_background'))
  }

  private async activateDirectoryEntry(entry: DirectoryEntry): Promise<void> {
    if (this.batchWorking || this.loading || this.folderWorking) {
      return
    }
    if (entry.folder) {
      this.openFolder(entry.folder.date)
    } else if (entry.video) {
      const video = entry.video
      if (this.multipleChooseState !== Visibility.Visible) {
        await this.clickItem(video)
      } else if (this.delMultipleList.some(item => item.date === video.date)) {
        this.delMultipleList = this.delMultipleList.filter(item => item.date !== video.date)
      } else {
        this.delMultipleList = [...this.delMultipleList, video]
      }
    }
  }

  @Builder
  private FolderNavigationBuilder() {
    Row({ space: 8 }) {
      DirectoryViewSwitch({
        directoryMode: this.directoryMode,
        enabled: !this.batchWorking && !this.loading && !this.folderWorking && this.folderDataReady &&
          this.multipleChooseState !== Visibility.Visible,
        onToggle: () => this.homeVideoListController.setDirectoryView(!this.directoryMode)
      })

      Row() {
        if (this.directoryMode) {
          DirectoryBreadcrumb({
            scroller: this.directoryScroller,
            items: this.directoryBreadcrumbItems,
            currentId: this.currentFolderDate,
            enabled: true,
            onSelect: (id: string) => this.openFolder(id)
          })
        } else {
          DirectoryFolderTab({
            item: {
              id: PrivacyFolderUtil.ALL,
              title: $r('app.string.privacy_all_videos'),
              count: this.allVideos.length
            },
            current: true,
            enabled: true,
            applyShadow: false,
            onSelect: () => this.scrollToDirectoryStart()
          })
        }
      }
      .layoutWeight(1)
    }
    .height(DIRECTORY_BAR_HEIGHT)
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .enabled(!this.batchWorking && !this.loading && !this.folderWorking && this.folderDataReady)
    .padding({ left: LIBRARY_PAGE_GUTTER, right: LIBRARY_PAGE_GUTTER })
  }

  private openPrivacySettings(): void {
    const options: PrivacyAuthOption[] = []
    if (canIUse('SystemCapability.UserIAM.UserAuth.Core')) {
      if (BiometricAccessUtil.checkAuthTypeSupported(userAuth.UserAuthType.FACE)) {
        options.push({ mode: PrivacyAuthMode.FACE, label: $r('app.string.privacy_auth_mode_face') })
      }
      if (BiometricAccessUtil.checkAuthTypeSupported(userAuth.UserAuthType.FINGERPRINT)) {
        options.push({ mode: PrivacyAuthMode.FINGERPRINT, label: $r('app.string.privacy_auth_mode_fingerprint') })
      }
    }
    options.push({ mode: PrivacyAuthMode.PASSWORD, label: $r('app.string.privacy_auth_mode_password') })
    const authMode = Preferences.getPrivacyAuthMode(PathUtils.appContext!)
    const selected = options.findIndex(option => option.mode === authMode)
    this.privacyAuthOptions = options
    this.privacyAuthSelected = selected >= 0 ? selected : options.length - 1
    this.isPresent = true
  }

  private changePrivacyAuthMode(index: number): void {
    const option = this.privacyAuthOptions[index]
    if (option) {
      try {
        Preferences.savePrivacyAuthMode(PathUtils.appContext!, option.mode)
        this.privacyAuthSelected = index
      } catch (error) {
        salmonLogger.addLog(TAG, `保存隐私空间进入方式失败: ${error}`, true)
        ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.privacy_auth_mode_save_failed').id))
      }
    }
  }

  @Builder
  private DirectoryToolbar() {
    Column({ space: DIRECTORY_TOOLBAR_GAP }) {
      this.SearchBuilder()
      this.FolderNavigationBuilder()
    }.width('100%')
  }

  private refreshLibrary(): void {
    try {
      this.allVideos = Preferences.getVideoMetaDataEncryption(PathUtils.appContext!, true)
      try {
        this.folderState = Preferences.getPrivacyFolders(PathUtils.appContext!)
        this.folderDataReady = true
      } catch (_) {
        // 文件夹数据读取失败时仍能访问全部视频，但禁止用空索引覆盖原有归属。
        this.folderDataReady = false
        this.currentFolderDate = ''
        ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.privacy_folder_load_failed').id))
      }
      this.applySearch()
    } catch (_) {
      salmonLogger.addLog(TAG, '隐私空间数据读取失败，保留现有视图', true)
    }
  }

  private async updateFolders(update: (state: PrivacyFolderState, videos: VideoMetadata[]) => PrivacyFolderState):
    Promise<boolean> {
    if (!this.pageActive || this.batchWorking || this.loading || this.folderWorking ||
      !this.folderDataReady) {
      return false
    }
    this.folderWorking = true
    const lock = ConcurrencyManagerUtil.getLock('global_data')
    let acquired = false
    try {
      await lock.acquire()
      acquired = true
      if (!this.pageActive) {
        return false
      }
      const videos = Preferences.getVideoMetaDataEncryption(PathUtils.appContext!, true)
      const next = update(Preferences.getPrivacyFolders(PathUtils.appContext!), videos)
      Preferences.savePrivacyFolders(PathUtils.appContext!, next)
      this.folderState = next
      this.allVideos = videos
      this.applySearch()
      return true
    } catch (error) {
      const reason = (error as Error).message
      let message: Resource = $r('app.string.privacy_folder_operation_failed')
      if (reason === 'privacy_folder_invalid_name') {
        message = $r('app.string.privacy_folder_invalid_name')
      }
      if (reason === 'same_folder_name_exists') {
        message = $r('app.string.same_folder_name_exists')
      }
      if (reason === 'target_folder_not_found') {
        message = $r('app.string.target_folder_missing')
      }
      if (reason === 'privacy_folder_cycle') {
        message = $r('app.string.cannot_move_into_self')
      }
      salmonLogger.addLog(TAG, '隐私文件夹操作失败，保留视频和已有归属', true)
      if (this.pageActive) {
        ToolsUtil.showToast(ToolsUtil.getStringResource(message.id))
      }
      return false
    } finally {
      if (acquired) {
        lock.release()
      }
      this.folderWorking = false
    }
  }

  private openFolder(date: string): void {
    if (!this.directoryMode || this.batchWorking || this.loading || this.folderWorking) {
      return
    }
    this.closeMultipleChoose()
    this.currentFolderDate = date
    this.searchValue = ''
    this.applySearch()
    this.scrollToDirectoryStart()
  }

  private scrollToDirectoryStart(): void {
    try {
      this.activeDirectoryScroller().scrollTo({ xOffset: 0, yOffset: 0, animation: false })
    } catch (_) {
      // 从空目录切回时滚动容器尚未挂载，新容器默认从顶部开始。
    }
  }

  private openParentFolder(): void {
    if (this.directoryMode && this.currentFolderDate !== '') {
      this.openFolder(this.currentFolder?.parent_date ?? '')
    }
  }

  private activeDirectoryScroller(): ListScroller {
    return this.useWaterFlow ? this.waterFlowScroller : this.listScroller
  }

  private createFolder(): void {
    if (this.batchWorking || this.loading || this.folderWorking || !this.folderDataReady) {
      return
    }
    this.folderDialog = new CustomDialogController({
      builder: AddFileFolderNameDialog({
        foldersOverride: this.privateFolders,
        initialParentDate: this.currentFolder?.date ?? null,
        onCreateFolder: (name: string, parentDate: string | null): void => {
          void this.updateFolders((state: PrivacyFolderState): PrivacyFolderState =>
          PrivacyFolderUtil.create(state, name, parentDate))
        }
      }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK
      }) : undefined
    })
    this.folderDialog.open()
  }

  private renameFolder(folder: FileFolder): void {
    DataSyncUtil.editingFolder = folder
    this.folderDialog = new CustomDialogController({
      builder: RenameDialog({
        title: $r('app.string.rename_new_folder'), renameTarget: 'folder',
        onConfirm: (name: string): void => {
          void this.updateFolders((state: PrivacyFolderState): PrivacyFolderState =>
          PrivacyFolderUtil.rename(state, folder.date, name))
        }
      }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK
      }) : undefined
    })
    this.folderDialog.open()
  }

  private moveFolder(folder: FileFolder): void {
    this.folderDialog = new CustomDialogController({
      builder: FolderPickerDialog({
        title: $r('app.string.move_folder'),
        folders: this.privateFolders,
        initialDate: folder.parent_date ?? '',
        excludedDates: Array.from(FolderHierarchy.descendants(this.privateFolders, folder.date)),
        onConfirm: (date: string): void => {
          void this.updateFolders((state: PrivacyFolderState): PrivacyFolderState =>
          PrivacyFolderUtil.moveFolder(state, folder.date, date || null))
        }
      }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK
      }) : undefined
    })
    this.folderDialog.open()
  }

  private removeFolder(folder: FileFolder): void {
    this.folderDialog = new CustomDialogController({
      builder: InfoConfirmDialog({
        textInfo: $r('app.string.privacy_folder_delete_confirm'),
        confirm: (): void => {
          void this.runBatchOperation('delete', [], folder.date)
        }
      }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK
      }) : undefined
    })
    this.folderDialog.open()
  }

  private chooseMoveTarget(dates: string[]): void {
    if (dates.length === 0 || this.batchWorking || this.loading || this.folderWorking || !this.folderDataReady) {
      return
    }
    const selected = new Set(dates)
    this.folderDialog = new CustomDialogController({
      builder: FolderPickerDialog({
        folders: this.privateFolders,
        initialDate: this.currentFolder?.date ?? '',
        onConfirm: async (date: string): Promise<void> => {
          const saved =
            await this.updateFolders((state: PrivacyFolderState, videos: VideoMetadata[]): PrivacyFolderState =>
            PrivacyFolderUtil.moveVideos(state,
              videos.filter(video => selected.has(video.date)).map(video => video.date), date))
          if (saved && this.pageActive) {
            this.closeMultipleChoose()
          }
        }
      }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK
      }) : undefined
    })
    this.folderDialog.open()
  }

  private registerKnockFilesMonitor(): void {
    if (this.knockFilesMonitorRegistered) {
      return
    }
    try {
      UIUtils.addMonitor(this.privacyState, 'receivedFilesVersion', (mon: IMonitor): void => {
        this.onKnockFilesReceived(mon)
      })
      this.knockFilesMonitorRegistered = true
    } catch (error) {
      salmonLogger.addLog(TAG, `注册碰一碰文件监听失败: ${error}`, true)
    }
  }

  private unregisterKnockFilesMonitor(): void {
    if (!this.knockFilesMonitorRegistered) {
      return
    }
    this.knockFilesMonitorRegistered = false
    try {
      UIUtils.clearMonitor(this.privacyState, 'receivedFilesVersion')
    } catch (error) {
      salmonLogger.addLog(TAG, `注销碰一碰文件监听失败: ${error}`, true)
    }
  }

  private closeMultipleChoose() {
    if (this.batchWorking) {
      return
    }
    XAnimation.runWithAnimation(() => {
      this.multipleChooseState = Visibility.None
    })
    this.delMultipleList = []
  }

  private areAllVisibleSelected(): boolean {
    const selected = new Set(this.delMultipleList.map(item => item.date))
    return this.video_meta_data_encryption.length > 0 &&
      this.video_meta_data_encryption.every(item => selected.has(item.date))
  }

  private toggleSelectAll(): void {
    if (this.batchWorking || this.loading) {
      return
    }
    const visible = new Set(this.video_meta_data_encryption.map(item => item.date))
    const hiddenSelection = this.delMultipleList.filter(item => !visible.has(item.date))
    this.delMultipleList = this.areAllVisibleSelected() ? hiddenSelection :
      [...hiddenSelection, ...this.video_meta_data_encryption]
  }

  private syncSelectedItems(): void {
    const selected = new Set((this.delMultipleList ?? []).map(item => item.date))
    this.delMultipleList = this.allVideos.filter(item => selected.has(item.date))
  }

  private confirmBatchDelete(): void {
    if (this.batchWorking || this.loading || this.delMultipleList.length === 0) {
      return
    }
    this.pendingBatchDeleteDates = this.delMultipleList.map(item => item.date)
    this.batchDeleteConfirmDialog.open()
  }

  private async batchDeleteItems(): Promise<void> {
    const dates = this.pendingBatchDeleteDates.slice()
    this.pendingBatchDeleteDates = []
    await this.runBatchOperation('delete', dates)
  }

  private async batchExportItems(): Promise<void> {
    await this.runBatchOperation('export', this.delMultipleList.map(item => item.date))
  }

  private async runBatchOperation(operation: 'delete' | 'export', dates: string[], folderDate?: string): Promise<void> {
    if (this.batchWorking || this.loading || this.folderWorking || !this.pageActive ||
      (dates.length === 0 && folderDate === undefined) || (folderDate !== undefined && !this.folderDataReady)) {
      return
    }
    this.batchWorking = true
    this.batchStopping = false
    this.batchCancelled = false
    this.processedItems = 0
    this.failedCount = 0
    this.currentFileName = ''
    this.totalItems = dates.length
    const isCancelled = (): boolean => this.batchCancelled || !this.pageActive
    const onProgress = (info: MediaBatchProgress): void => {
      if (!this.pageActive) {
        return
      }
      this.processedItems = info.processedItems
      this.totalItems = info.totalItems
      this.currentFileName = info.currentFileName
      this.failedCount = info.failedCount
    }
    try {
      let result: MediaBatchResult
      if (folderDate !== undefined && operation === 'delete') {
        // 文件夹删除按完整归属递归执行，不能使用当前目录或搜索结果作为删除范围。
        result = await PrivacyBatchDeleteUtil.deleteFolder(folderDate, isCancelled, onProgress)
      } else {
        // 固定用户确认的 ID，以最新完整记录定位，不使用搜索下标或过期的导入 URI。
        const selected = new Set(dates)
        const selectedItems = Preferences.getVideoMetaDataEncryption(PathUtils.appContext!, true)
          .filter(item => selected.has(item.date))
        if (selectedItems.some(item => !item.date || item.date === '.' || item.date === '..' ||
          /[\\/\u0000]/.test(item.date))) {
          throw new Error('Invalid private media ID')
        }
        const items = selectedItems.map((item): VideoMetadata => {
          const privateItem = JSON.parse(JSON.stringify(item)) as VideoMetadata
          privateItem.uri = PathUtils.videoPath + item.date
          return privateItem
        })
        this.totalItems = items.length
        result = operation === 'delete' ?
          await PrivacyBatchDeleteUtil.deleteItems(items, isCancelled, onProgress) :
          await SelectFileUtil.exportFiles(items, PathUtils.appContext!, isCancelled, onProgress)
      }
      if (this.pageActive) {
        this.refreshLibrary()
        ToolsUtil.showToast(ToolsUtil.getStringResource(
          (result.cancelled ? $r('app.string.privacy_batch_cancelled') :
            folderDate !== undefined && result.failedCount > 0 ?
              $r('app.string.privacy_folder_delete_incomplete') : operation === 'delete' ?
              $r('app.string.privacy_batch_delete_result') : $r('app.string.privacy_batch_export_result')).id,
          result.successDates.length, result.failedCount))
      }
    } catch (_) {
      salmonLogger.addLog(TAG, '隐私空间批量操作失败', true)
      if (this.pageActive) {
        this.refreshLibrary()
        ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.privacy_batch_failed').id))
      }
    } finally {
      this.batchWorking = false
      if (this.pageActive) {
        this.batchStopping = false
        if (operation === 'delete' && this.delMultipleList.length === 0) {
          this.closeMultipleChoose()
        }
      }
    }
  }

  private updateActiveAlphabet(): void {
    const list = this.directoryEntries
    const letterSet = new Set<string>()
    for (const item of list) {
      letterSet.add(this.directoryEntryLetter(item))
    }
    let alphabet = FULL_ALPHABET.filter(letter => letterSet.has(letter))
    if (!this.currentSortAsc) {
      alphabet = alphabet.reverse()
    }
    this.activeAlphabet = alphabet
    this.indexerSelected = 0
  }

  private directoryEntryLetter(entry: DirectoryEntry): string {
    return MediaSortUtil.getFirstLetter(entry.folder?.name ?? entry.video?.title ?? '')
  }

  private scrollToLetter(letter: string): void {
    const index = this.directoryEntries.findIndex(entry => this.directoryEntryLetter(entry) === letter)
    if (index >= 0) {
      this.activeDirectoryScroller().scrollToIndex(index)
    }
  }

  private updateIndexerOnScroll(index: number): void {
    const entry = this.directoryEntries[index]
    if (!this.showAlphabetIndexer || !entry) {
      return
    }
    const letter = this.directoryEntryLetter(entry)
    const targetIndex = this.activeAlphabet.indexOf(letter)
    if (targetIndex !== -1 && targetIndex !== this.indexerSelected) {
      this.indexerSelected = targetIndex
    }
  }

  private handleSort(field: SortField, defaultAsc: boolean) {
    if (this.batchWorking || this.loading) {
      return
    }
    if (this.currentSortField === field) {
      this.currentSortAsc = !this.currentSortAsc
    } else {
      this.currentSortField = field
      this.currentSortAsc = defaultAsc
    }
    Preferences.saveSortField(PathUtils.appContext!, this.currentSortField)
    Preferences.saveSortAsc(PathUtils.appContext!, this.currentSortAsc)
    this.applySearch()
  }

  private handlePinyinSortChange(value: boolean) {
    if (this.batchWorking || this.loading) {
      return
    }
    this.pinyinSort = value
    Preferences.savePinyinSort(PathUtils.appContext!, this.pinyinSort)
    if (this.currentSortField === SortField.NAME) {
      this.applySearch()
    }
  }

  private async applySearch(): Promise<void> {
    if (!this.pageActive) {
      return
    }
    const version = ++this.searchSortVersion
    const directoryMode = this.directoryMode
    this.privateFolders = PrivacyFolderUtil.project(this.folderState, this.allVideos)
    const validDates = new Set(this.privateFolders.map(folder => folder.date))
    if (this.currentFolderDate !== '' && !validDates.has(this.currentFolderDate)) {
      this.currentFolderDate = this.folderPath.slice().reverse().find(folder => validDates.has(folder.date))?.date ?? ''
    }
    const query = this.searchValue.trim().toLocaleLowerCase()
    this.folderPath = this.directoryIndex.path(this.currentFolderDate)
    let childFolders: FileFolder[] = []
    if (directoryMode) {
      childFolders = await MediaSortUtil.sortFolderByNameProcess(
        this.directoryIndex.childFolders(this.currentFolderDate || null)
          .filter(folder => !query || folder.name.toLocaleLowerCase().includes(query)), true, this.pinyinSort)
      if (!this.pageActive || version !== this.searchSortVersion || directoryMode !== this.directoryMode) {
        return
      }
    }
    const scoped = PrivacyFolderUtil.videosIn(this.folderState, this.allVideos,
      directoryMode ? this.currentFolderDate : PrivacyFolderUtil.ALL)
    this.currentFolderVideoCount = scoped.length
    let visibleVideos = query
      ? MediaLibraryService.getItemFromSearch(scoped, this.searchValue) : scoped
    if (this.currentSortField === SortField.NAME) {
      visibleVideos = await MediaSortUtil.sortByNameProcess(visibleVideos, this.currentSortAsc, this.pinyinSort)
      if (!this.pageActive || version !== this.searchSortVersion || directoryMode !== this.directoryMode) {
        return
      }
    } else if (this.currentSortField === SortField.DATETIME) {
      visibleVideos = MediaSortUtil.sortByDatetimeProcess(visibleVideos, this.currentSortAsc)
    } else if (this.currentSortField === SortField.TIME) {
      visibleVideos = MediaSortUtil.sortByTimeProcess(visibleVideos, this.currentSortAsc)
    } else if (this.currentSortField === SortField.RECENT_PLAY) {
      visibleVideos = MediaSortUtil.sortByRecentPlayProcess(visibleVideos, this.currentSortAsc)
    }
    this.childFolders = childFolders
    this.video_meta_data_encryption = visibleVideos
    this.videoDataSource.updateData(visibleVideos)
    this.syncSelectedItems()
  }
}
