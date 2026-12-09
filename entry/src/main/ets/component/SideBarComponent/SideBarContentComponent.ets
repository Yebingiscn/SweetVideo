import { FileFolderDataSource } from '../../utils/DataUtil'
import { AddNetworkStreamDialog } from '../Dialog/AddNetworkStreamDialog'
import { FileFolder } from '../../interfaces/FileFolderInterface'
import {
  ButtonFancyModifier,
  ImageFancyModifier,
  SymbolGlyphFancyModifier
} from '../../common/AttributeModifierConfig'
import { VideoListController } from '../../controller/VideoListController'
import { SideBarController } from './SideBar'
import type { ProgressInfo } from '../../utils/FileProcessorUtil'
import lazy { importAndProcessFiles } from '../../utils/FileProcessorUtil'
import ToolsUtil from '../../utils/ToolsUtil'
import {
  CapsuleSegmentButtonV2,
  ColorMetrics,
  SegmentButtonV2ItemOptions,
  SegmentButtonV2Items,
  uiMaterial
} from '@kit.ArkUI'
import { IMenuItem } from '../../interfaces/IMenuItemInterface'
import NavigationAddress from '../../common/NavigationCommon'
import Preferences from '../../database/Preferences'
import { XAnimation } from '../../utils/AnimationUtil'
import HomeSidebarLayout from '../../utils/HomeSidebarLayout'
import { SafeHeight, Setting } from '../../utils/ObservedUtil'
import { HiCar } from '../../utils/HiCarUtil'
import { PathUtils } from '../../utils/PathUtils'
import SelectFileUtil from '../../utils/SelectFileUtil'
import TimeUtil from '../../utils/TimeUtil'
import VideoUtils from '../../utils/VideoUtil'
import { userData, userLoginBuilder } from '../common/UserLoginComponent'
import { FolderSelectMenuBuilder } from '../FileFolderComponent/FileFolderSelectBuilder'
import { SideBarFolderComponent } from './SideBarFolderComponent'
import { LibraryKeyboard } from '../../utils/KeyboardShortcuts'
import { MaterialCapability } from '../../common/MaterialCapability'

@ComponentV2
export struct SideBarContentComponent {
  @Consumer() libraryKeyboard: LibraryKeyboard = new LibraryKeyboard()
  @Require @Param sidebarWidth: number = HomeSidebarLayout.minWidth
  @Param sideBarController: SideBarController = new SideBarController()
  @Param pathStack: NavPathStack = new NavPathStack()
  @Param videoListController: VideoListController = new VideoListController()
  @Param fileFolderSource: FileFolderDataSource = new FileFolderDataSource([])
  @Param file_folder_list: FileFolder[] = []
  @Param scrollToFolderDate: string = ''
  @Local isLogin: boolean = false
  @Local folderDeleting: boolean = false
  @Param sideBarScroller: Scroller = new Scroller()
  @Param sidebarHeaderScroller: Scroller = new Scroller()
  @Local sidebarViewportHeight: number = 1
  @Local localContentHeight: number = 0
  @Local networkContentHeight: number = 0
  @Local currentSourceTab: number = 0
  @Local segmentItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: ToolsUtil.getStringResource($r('app.string.segment_local').id) } as SegmentButtonV2ItemOptions,
    { text: ToolsUtil.getStringResource($r('app.string.segment_network').id) } as SegmentButtonV2ItemOptions
  ])
  @Local itemSelectedBackgroundColor: ColorMetrics | undefined = undefined
  @Local itemSelectedFontColor: ColorMetrics | undefined = undefined
  addNetworkStreamDialogController: CustomDialogController = new CustomDialogController({
    builder: AddNetworkStreamDialog({
      onStreamAdded: () => {
      }
    }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK
    }) : undefined
  })

  @Computed
  get sidebarPageHeight(): number {
    const contentHeight = this.currentSourceTab === 0 ? this.localContentHeight : this.networkContentHeight
    return Number.isFinite(contentHeight) && contentHeight > 0 ?
      Math.min(this.sidebarViewportHeight, contentHeight) : this.sidebarViewportHeight
  }

  @Event fileFolderListChange: (folders: FileFolder[]) => void = () => {
  }
  @Event scrollToFolderDateChange: (date: string) => void = () => {
  }
  @Event onFolderTreeIndicesChange: (indices: Map<string, number>) => void = () => {
  }
  @Event searchValueClear: () => boolean = () => false
  @Event onImportProgress: (info: ProgressInfo) => void = () => {
  }
  @Event onImportLoading: (loading: boolean) => void = () => {
  }
  @Event onImportTotal: (total: number) => void = () => {
  }

  aboutToAppear(): void {
    this.libraryKeyboard.onImport = async (folders: boolean): Promise<void> => {
      this.sideBarController.closeIfOverlay(false)
      if (folders) {
        await this.importMediaFolders()
      } else {
        await this.toMetaData(
          await SelectFileUtil.selectFromFileManager('video'), this.videoListController.folder)
      }
    }
    try {
      this.itemSelectedBackgroundColor = ColorMetrics.resourceColor($r('app.color.main_color'))
      this.itemSelectedFontColor = ColorMetrics.resourceColor($r('sys.color.white'))
    } catch (_error) {
    }
  }

  @Builder
  SelectFileMenuBuilder() {
    FolderSelectMenuBuilder(this.getSelectFileMenus())
  }

  async toMetaData(fileList: string[], fileFolder?: FileFolder,
    importRootUri?: string, importRootFolderName?: string) {
    await importAndProcessFiles(
      fileList,
      this.videoListController.videoDataSource?.getAllData() ?? [],
      (info: ProgressInfo) => {
        this.onImportProgress(info)
      },
      (loading: boolean) => {
        this.onImportLoading(loading)
      },
      (totalItems: number) => {
        this.onImportTotal(totalItems)
      },
      fileFolder,
      () => {
        const currentFolderDate = this.videoListController.folder?.date
        const latestFolders = Preferences.getFileFolder(PathUtils.appContext!)
        const targetFolder = currentFolderDate
          ? latestFolders.find(f => f.date === currentFolderDate) ?? latestFolders[0]
          : latestFolders[0]
        const updatedFolders = VideoUtils.refresh(this.videoListController, this.fileFolderSource, targetFolder)
        this.fileFolderListChange(updatedFolders)
      },
      importRootUri,
      importRootFolderName
    )
  }

  @Builder
  ImportActions() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row() {
        SymbolGlyph($r('sys.symbol.plus_square'))
          .attributeModifier(new SymbolGlyphFancyModifier(25, '', ''))
        Text($r('app.string.import_from_videos'))
          .fontSize(15)
          .margin({ left: 10, right: 12 })
          .textOverflow({ overflow: TextOverflow.MARQUEE })
      }
    }
    .align(Alignment.Start)
    .padding({ left: 16, right: 16 })
    .attributeModifier(new ButtonFancyModifier('100%', 60))
    .backgroundColor(Color.Transparent)
    .animation({ duration: 300, curve: Curve.Ease })
    .bindMenu(this.SelectFileMenuBuilder, {
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THICK
      }) : undefined
    })
    .width('100%')

    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row() {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .attributeModifier(new SymbolGlyphFancyModifier(25, '', ''))
        Text($r('app.string.global_search'))
          .fontSize(15)
          .margin({ left: 10, right: 12 })
      }
    }
    .align(Alignment.Start)
    .padding({ left: 16, right: 16 })
    .attributeModifier(new ButtonFancyModifier('100%', 60))
    .backgroundColor(Color.Transparent)
    .onClick(() => {
      this.pathStack.pushPathByName(NavigationAddress.GLOBAL_SEARCH, null)
    })
  }

  build() {
    Column() {
      this.SidebarCard()
    }
    .width(this.sidebarWidth)
    .height('100%')
    .clip(true)
    .translate({ x: this.sideBarController.isShow ? 0 : -this.sidebarWidth })
    .animation({
      duration: this.sideBarController.mode === SideBarContainerType.Embed ? HomeSidebarLayout.embedAnimationDuration : 0,
      curve: Curve.Ease
    })
    .padding({
      left: 12,
      right: this.sideBarController.mode === SideBarContainerType.Embed ? 8 : 12,
      // HiCar 的系统区域已在首页容器避让，侧栏只留自身边距。
      top: HiCar.enabled ? 12 : SafeHeight.topSafeHeight + 12,
      bottom: HiCar.enabled ? 0 : SafeHeight.bottomSafeHeight
    })
    .backgroundColor(Color.Transparent)
    .enabled(this.sideBarController.isShow && !this.folderDeleting)
    .accessibilityLevel(this.sideBarController.isShow ? 'auto' : 'no-hide-descendants')
    .transition(TransitionEffect.translate({ x: -300 })
      .combine(TransitionEffect.OPACITY)
      .animation(XAnimation.getAnimationCurve()))
    // 嵌入式侧栏收起时仍绘制滑出帧，超出首页内容区的部分由父容器裁剪。
    .visibility(this.sideBarController.mode === SideBarContainerType.Embed ? Visibility.Visible :
      this.sideBarController.visibility)
    // 账号弹层只绑定一次，不随滚动或分页销毁。
    .bindSheet(this.isLogin, userLoginBuilder(() => {
      this.isLogin = false
      this.pathStack.pushPathByName(NavigationAddress.VIP_PAGE, true)
    }), {
      detents: [SheetSize.FIT_CONTENT],
      height: SheetSize.MEDIUM,
      preferType: SheetType.CENTER,
      enableOutsideInteractive: false,
      dragBar: true,
      showClose: true,
      title: { title: $r('app.string.account_info') },
      onWillDismiss: () => {
        this.isLogin = false
      },
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THICK,
      }) : undefined
    })
  }

  @Builder
  private SidebarHeader() {
    // 公共头部参与纵向滚动，但位于横向分页外，只构建一次。
    Column() {
      Row() {
        Text($r('app.string.EntryAbility_label'))
          .fontSize(20)
          .fontColor($r('app.color.text_color'))
          .fontWeight(FontWeight.Bold)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.MARQUEE })
        Text(TimeUtil.getTextByTime())
          .fontSize(15)
          .fontColor($r('app.color.text_color'))
          .maxLines(1)
          .layoutWeight(1)
          .textOverflow({ overflow: TextOverflow.MARQUEE })
          .margin({ left: 5, right: 12 })
      }
      .alignItems(VerticalAlign.Bottom)
      .width('100%')
      .justifyContent(FlexAlign.Start)
      .clickEffect({ level: ClickEffectLevel.HEAVY, scale: 0.9 })
      .onClick(() => {
        ToolsUtil.startVibration()
        ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.toast_easter_egg').id))
      })

      Row() {
        Image(userData?.userAvatar || $r("app.media.Foreground"))
          .attributeModifier(new ImageFancyModifier(20, 45, 45))
          .margin({ left: 10 })
        Column({ space: 2 }) {
          Text(userData.isLogin ? (userData.nickName || ToolsUtil.getStringResource($r('app.string.logged_in').id)) :
            ToolsUtil.getStringResource($r('app.string.tap_to_login').id))
            .fontColor($r('app.color.text_color'))
            .fontSize(15)
            .textOverflow({ overflow: TextOverflow.MARQUEE })
          if (userData.isLogin) {
            Text(userData.isVip ? $r('app.string.vip_label') : $r('app.string.non_vip'))
              .fontSize(10)
              .fontColor(userData.isVip ? $r('sys.color.white') : $r('sys.color.black'))
              .backgroundColor(userData.isVip ? $r('app.color.main_color') : '#c1b2a3')
              .fontWeight(userData.isVip ? FontWeight.Bold : FontWeight.Normal)
              .borderRadius(6)
              .padding({
                left: 5,
                right: 5,
                top: 2,
                bottom: 2
              })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .margin({ left: 10, right: 12 })
      }
      .height(65)
      .onClick(() => {
        this.isLogin = true
      })
      .clickEffect({ level: ClickEffectLevel.HEAVY, scale: 0.9 })
      .margin({ top: 6 })
      .justifyContent(FlexAlign.Start)
      .backgroundColor($r('app.color.list_item_background'))
      .borderRadius(16)

      // 快捷入口：设置 + 最近播放（从底部移到顶部）
      Row() {
        Column() {
          SymbolGlyph($r('sys.symbol.gearshape'))
            .attributeModifier(new SymbolGlyphFancyModifier(22, '', ''))
          Text($r('app.string.setting'))
            .fontSize(11)
            .fontColor($r('app.color.text_color'))
            .margin({ top: 4 })
        }
        .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.8 })
        .layoutWeight(1)
        .padding({ top: 12, bottom: 12 })
        .alignItems(HorizontalAlign.Center)
        .onClick(() => {
          this.sideBarController.closeIfOverlay(false)
          this.pathStack.pushPathByName(NavigationAddress.SETTING_PAGE, null)
        })

        Column() {
          SymbolGlyph($r('sys.symbol.clock'))
            .attributeModifier(new SymbolGlyphFancyModifier(22, '', ''))
          Text($r('app.string.recent_play'))
            .fontSize(11)
            .fontColor($r('app.color.text_color'))
            .margin({ top: 4 })
        }
        .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.8 })
        .layoutWeight(1)
        .padding({ top: 12, bottom: 12 })
        .alignItems(HorizontalAlign.Center)
        .onClick(() => {
          this.sideBarController.closeIfOverlay(false)
          this.pathStack.pushPathByName(NavigationAddress.RECENT_PLAY, true)
        })
      }
      .width('100%')
      .margin({ top: 6 })
      .backgroundColor($r('app.color.list_item_background'))
      .borderRadius(16)

      // 本地/网络切换 - CapsuleSegmentButtonV2
      CapsuleSegmentButtonV2({
        items: this.segmentItems,
        selectedIndex: this.currentSourceTab,
        itemSelectedFontColor: this.itemSelectedFontColor,
        itemSelectedBackgroundColor: this.itemSelectedBackgroundColor,
        enableStateAnimation: true,
        onItemClicked: (index: number) => {
          this.currentSourceTab = index
        },
        backgroundSystemMaterial: new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
          colorInvert: true,
          interactive: true,
          lightEffect: {}
        })
      })
        .margin({ top: 6, bottom: 6 })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12 })
  }

  @Builder
  private SidebarCard() {
    // 短分页按内容收缩，长分页仍有界，避免空占整屏或把虚拟列表展开成全量内容。
    Scroll(this.sidebarHeaderScroller) {
      Column() {
        this.SidebarHeader()
        Swiper() {
          SideBarFolderComponent({
            sideBarController: this.sideBarController,
            videoListController: this.videoListController,
            fileFolderSource: this.fileFolderSource,
            file_folder_list: this.file_folder_list,
            sideBarScroller: this.sideBarScroller,
            currentSourceTab: this.currentSourceTab,
            onContentHeightChange: (height: number) => {
              if (Number.isFinite(height) && height > 0 && Math.abs(height - this.localContentHeight) > 0.5) {
                this.localContentHeight = height
              }
            },
            // 闭包保留父组件上下文，避免 BuilderParam 将 this 切换到文件夹子组件。
            importActions: () => {
              this.ImportActions()
            },
            fileFolderListChange: this.fileFolderListChange,
            scrollToFolderDateChange: this.scrollToFolderDateChange,
            onFolderTreeIndicesChange: this.onFolderTreeIndicesChange,
            searchValueClear: this.searchValueClear,
            onDeletingChange: (deleting: boolean) => {
              this.folderDeleting = deleting
            }
          })

          // Tab 1: 网络
          List() {
            ListItem() {
              Column({ space: 8 }) {
                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Row() {
                    SymbolGlyph($r('sys.symbol.switch_TV'))
                      .attributeModifier(new SymbolGlyphFancyModifier(25, '', ''))
                    Text($r('app.string.stream'))
                      .fontSize(15)
                      .margin({ left: 10, right: 12 })
                      .textOverflow({ overflow: TextOverflow.MARQUEE })
                  }
                }
                .align(Alignment.Start)
                .padding({ left: 16, right: 16 })
                .attributeModifier(new ButtonFancyModifier('100%', 60))
                .backgroundColor(Color.Transparent)
                .animation({ duration: 300, curve: Curve.Ease })
                .onClick(() => {
                  this.sideBarController.closeIfOverlay(false)
                  this.pathStack.pushPathByName(NavigationAddress.STREAM_PAGE, null)
                })

                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Row() {
                    SymbolGlyph($r('sys.symbol.TV_tv'))
                      .attributeModifier(new SymbolGlyphFancyModifier(25, '', ''))
                    Text('IPTV')
                      .fontSize(15)
                      .margin({ left: 10, right: 12 })
                      .textOverflow({ overflow: TextOverflow.MARQUEE })
                  }
                }
                .align(Alignment.Start)
                .padding({ left: 16, right: 16 })
                .attributeModifier(new ButtonFancyModifier('100%', 60))
                .backgroundColor(Color.Transparent)
                .animation({ duration: 300, curve: Curve.Ease })
                .onClick(() => {
                  this.sideBarController.closeIfOverlay(false)
                  this.pathStack.pushPathByName(NavigationAddress.IPTV_SOURCE_PAGE, null)
                })

                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Row() {
                    SymbolGlyph($r('sys.symbol.folder_badge_ellipsis'))
                      .attributeModifier(new SymbolGlyphFancyModifier(25, '', ''))
                    Text('SMB')
                      .fontSize(15)
                      .margin({ left: 10, right: 12 })
                      .textOverflow({ overflow: TextOverflow.MARQUEE })
                  }
                }
                .align(Alignment.Start)
                .padding({ left: 16, right: 16 })
                .attributeModifier(new ButtonFancyModifier('100%', 60))
                .backgroundColor(Color.Transparent)
                .animation({ duration: 300, curve: Curve.Ease })
                .onClick(() => {
                  this.sideBarController.closeIfOverlay(false)
                  this.pathStack.pushPathByName(NavigationAddress.SMB_PAGE, null)
                })

                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Row() {
                    SymbolGlyph($r('sys.symbol.folder_badge_ellipsis'))
                      .attributeModifier(new SymbolGlyphFancyModifier(25, '', ''))
                    Text('WebDAV')
                      .fontSize(15)
                      .margin({ left: 10, right: 12 })
                      .textOverflow({ overflow: TextOverflow.MARQUEE })
                  }
                }
                .align(Alignment.Start)
                .padding({ left: 16, right: 16 })
                .attributeModifier(new ButtonFancyModifier('100%', 60))
                .backgroundColor(Color.Transparent)
                .animation({ duration: 300, curve: Curve.Ease })
                .onClick(() => {
                  this.sideBarController.closeIfOverlay(false)
                  this.pathStack.pushPathByName(NavigationAddress.WEBDAV_PAGE, null)
                })

                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Row() {
                    SymbolGlyph($r('sys.symbol.folder_badge_ellipsis'))
                      .attributeModifier(new SymbolGlyphFancyModifier(25, '', ''))
                    Text('FTP')
                      .fontSize(15)
                      .margin({ left: 10, right: 12 })
                      .textOverflow({ overflow: TextOverflow.MARQUEE })
                  }
                }
                .align(Alignment.Start)
                .padding({ left: 16, right: 16 })
                .attributeModifier(new ButtonFancyModifier('100%', 60))
                .backgroundColor(Color.Transparent)
                .animation({ duration: 300, curve: Curve.Ease })
                .onClick(() => {
                  this.sideBarController.closeIfOverlay(false)
                  this.pathStack.pushPathByName(NavigationAddress.FTP_PAGE, null)
                })

                Button({ type: ButtonType.Normal, stateEffect: true }) {
                  Row() {
                    SymbolGlyph($r('sys.symbol.cloud'))
                      .attributeModifier(new SymbolGlyphFancyModifier(25, '', ''))
                    Text($r('app.string.huawei_drive'))
                      .fontSize(15)
                      .margin({ left: 10, right: 12 })
                      .textOverflow({ overflow: TextOverflow.MARQUEE })
                  }
                }
                .align(Alignment.Start)
                .padding({ left: 16, right: 16 })
                .attributeModifier(new ButtonFancyModifier('100%', 60))
                .backgroundColor(Color.Transparent)
                .animation({ duration: 300, curve: Curve.Ease })
                .onClick(() => {
                  this.sideBarController.closeIfOverlay(false)
                  this.pathStack.pushPathByName(NavigationAddress.HUAWEI_DRIVE_PAGE, null)
                })

              }
              .backgroundColor($r('app.color.list_item_background'))
              .width('100%')
              .borderRadius(16)
              .padding({ top: 4, bottom: 4 })
            }
            .onSizeChange((_oldValue: SizeResult, newValue: SizeResult) => {
              const height = Number(newValue.height)
              const contentHeight = height + 12
              if (Number.isFinite(height) && height > 0 && Math.abs(contentHeight - this.networkContentHeight) > 0.5) {
                this.networkContentHeight = contentHeight
              }
            })
          }
          .padding({ left: 8, right: 8 })
          .contentEndOffset(12)
          .fadingEdge(true)
          .align(Alignment.Top)
          .scrollBar(BarState.Off)
          .width('100%')
          .height('100%')
          .nestedScroll({
            scrollForward: NestedScrollMode.PARENT_FIRST,
            scrollBackward: NestedScrollMode.SELF_FIRST
          })
          .edgeEffect(EdgeEffect.None)
        }
        .index(this.currentSourceTab)
        .indicator(false)
        .height(this.sidebarPageHeight)
        .width('100%')
        .onChange((index: number) => {
          this.currentSourceTab = index
        })
      }
      .width('100%')
    }
    .align(Alignment.Top)
    .fadingEdge(true)
    .width('100%')
    .layoutWeight(1)
    .onSizeChange((_oldValue: SizeResult, newValue: SizeResult) => {
      const viewportHeight = Math.max(1, Number(newValue.height) - 2)
      if (Number.isFinite(viewportHeight) && Math.abs(viewportHeight - this.sidebarViewportHeight) > 0.5) {
        this.sidebarViewportHeight = viewportHeight
      }
    })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: false })
    .backgroundColor(
      Setting.backgroundImageSrc.length > 0 ? Color.Transparent : $r('app.color.start_window_background'))
    .borderRadius(24)
    .border({ width: 1, color: $r('app.color.sidebar_card_border') })
  }

  private getSelectFileMenus(): IMenuItem[] {
    return [
      {
        content: $r('app.string.import_from_videos'),
        shortcut: 'Ctrl+O',
        onAction: async () => {
          this.sideBarController.closeIfOverlay(false)
          await this.toMetaData(await SelectFileUtil.selectFromFileManager("video"),
            this.videoListController.folder)
        },
      },
      {
        content: `从下载文件夹导入（路径：Download/${ToolsUtil.getStringResource($r('app.string.EntryAbility_label')
          .id)}）`,
        onAction: async () => {
          this.sideBarController.closeIfOverlay(false)
          await this.toMetaData(await SelectFileUtil.getDownloadFilesUri(), undefined)
        },
      },
      {
        content: $r('app.string.import_from_album'),
        onAction: async () => {
          this.sideBarController.closeIfOverlay(false)
          await this.toMetaData(await SelectFileUtil.selectFromFileManager("album"),
            this.videoListController.folder)
        },
      },
      {
        content: $r('app.string.import_from_music'),
        onAction: async () => {
          this.sideBarController.closeIfOverlay(false)
          await this.toMetaData(await SelectFileUtil.selectFromFileManager("audio"),
            this.videoListController.folder)
        },
      },
      {
        content: $r('app.string.import_from_folder'),
        shortcut: 'Ctrl+Shift+O',
        onAction: async () => {
          this.sideBarController.closeIfOverlay(false)
          await this.importMediaFolders()
        },
      },
    ]
  }

  private async importMediaFolders(): Promise<void> {
    const imports = await SelectFileUtil.selectMediaFolders()
    if (imports.length === 0) {
      return
    }
    let emptyFolderCount = 0
    for (const folderImport of imports) {
      if (folderImport.files.length === 0) {
        emptyFolderCount++
        continue
      }
      const folderName =
        folderImport.name === '首页' ? ToolsUtil.getStringResource($r('app.string.home_folder_import').id) :
          folderImport.name
      await this.toMetaData(folderImport.files, undefined, folderImport.uri, folderName)
    }
    const currentFolderDate = this.videoListController.folder?.date
    const latestFolders = Preferences.getFileFolder(PathUtils.appContext!)
    const currentFolder =
      latestFolders.find((folder: FileFolder) => folder.date === currentFolderDate) ?? latestFolders[0]
    const updatedFolders = VideoUtils.refresh(this.videoListController, this.fileFolderSource, currentFolder)
    this.fileFolderListChange(updatedFolders)
    if (emptyFolderCount === imports.length) {
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.folder_no_importable_media').id))
    }
  }
}
