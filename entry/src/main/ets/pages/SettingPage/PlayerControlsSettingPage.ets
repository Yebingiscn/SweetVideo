import { hdsMaterial, HdsNavDestination, ScrollEffectType } from '@kit.UIDesignKit'
import { Binding, LengthMetrics, UIUtils } from '@kit.ArkUI'
import { SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit'
import {
  copyPlayerControlsProfile,
  getDefaultPlayerControlsProfile,
  isDefaultPlayerControlsProfile,
  PLAYER_CONTROLS_LAYOUT_VERSION,
  PlayerControlId,
  PlayerControlsLayoutConfig,
  PlayerControlsProfile,
  PlayerControlsSide,
  ResolvedPlayerControlsLayout,
  resolvePlayerControlsLayout
} from '../../utils/PlayerControlsLayout'
import { playerControlIcon, playerControlLabel } from '../../component/PlayerComponent/PlayerControlPresentation'
import { SettingsMenuItemBuilder } from '../../component/SettingComponent/SettingsMenuItem'
import { SettingsSegmentButtonItemBuilder } from '../../component/SettingComponent/SettingsSegmentButtonItem'
import { SettingsToggleItemBuilder } from '../../component/SettingComponent/SettingsToggleItem'
import { SafeHeight, Setting } from '../../utils/ObservedUtil'
import Preferences from '../../database/Preferences'
import { PathUtils } from '../../utils/PathUtils'
import ToolsUtil from '../../utils/ToolsUtil'

const SIDE_POSITIONS: PlayerControlsSide[] =
  [PlayerControlsSide.AUTO, PlayerControlsSide.LEFT, PlayerControlsSide.RIGHT]

let layoutSaveQueue: Promise<void> = Promise.resolve()
let layoutSaveVersion: number = 0

@ComponentV2
export struct PlayerControlsSettingPage {
  @Local private landscape: boolean = false
  private readonly defaultProfile: PlayerControlsProfile = getDefaultPlayerControlsProfile()
  private readonly scroller: Scroller = new Scroller()

  @Computed
  get customProfile(): PlayerControlsProfile | undefined {
    const layout = Setting.playerControlsLayout
    return this.landscape ? layout.landscape : layout.portrait
  }

  @Computed
  get profile(): PlayerControlsProfile {
    return this.customProfile ?? this.defaultProfile
  }

  @Computed
  get previewLayout(): ResolvedPlayerControlsLayout {
    const profile = this.customProfile
    if (!profile) {
      return {
        top: {
          visible: this.defaultProfile.top.filter(id => this.landscape || id !== PlayerControlId.ASPECT),
          overflow: [],
          pictureInPictureBeforeTitle: true
        },
        bottom: { visible: this.defaultProfile.bottom, overflow: [] }
      }
    }
    return resolvePlayerControlsLayout(profile, this.landscape ? 844 : 390, this.landscape ? 390 : 844, {
      videoTrack: true, chapters: true, aspect: this.landscape
    })
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 16 }) {
          this.OrientationSelector()
          this.Preview()
          this.EditActions()

          Text($r('app.string.player_controls_overflow_tip'))
            .fontSize(13)
            .fontColor($r('sys.color.font_secondary'))
            .width('100%')

          this.ControlGroup(true)
          this.ControlGroup(false)
          this.SideTools()
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .constraintSize({ maxWidth: 680 })
        .padding({
          left: 16,
          right: 16,
          top: 12,
          bottom: SafeHeight.bottomSafeHeight + 16
        })
      }
      .clip(false)
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
    }
    .hideToolBar(true)
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      padding: { start: LengthMetrics.vp(5), end: LengthMetrics.vp(5) },
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR,
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(20)
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        },
        originalStyle: {
          backgroundStyle: {
            backgroundColor: $r('sys.color.ohos_id_color_background'),
          },
          contentStyle: {
            titleStyle: {
              mainTitleColor: $r('sys.color.font_primary'),
              subTitleColor: $r('sys.color.font_secondary')
            },
            menuStyle: {
              backgroundColor: $r('sys.color.comp_background_tertiary'),
              iconColor: $r('sys.color.icon_primary')
            },
            backIconStyle: {
              backgroundColor: $r('sys.color.comp_background_tertiary'),
              iconColor: $r('sys.color.icon_primary')
            }
          }
        },
        scrollEffectStyle: {
          backgroundStyle: {
            backgroundColor: $r('sys.color.ohos_id_color_background_transparent'),
          },
          contentStyle: {
            titleStyle: {
              mainTitleColor: $r('sys.color.font_primary'),
              subTitleColor: $r('sys.color.font_secondary')
            },
            menuStyle: {
              backgroundColor: $r('sys.color.comp_background_tertiary'),
              iconColor: $r('sys.color.icon_primary')
            },
            backIconStyle: {
              backgroundColor: $r('sys.color.comp_background_tertiary'),
              iconColor: $r('sys.color.icon_primary')
            }
          }
        }
      },
      content: { title: { mainTitle: $r('app.string.player_controls_layout') } }
    })
    .backgroundColor($r('app.color.start_window_background'))
    .hideBackButton(false)
    .bindToScrollable([this.scroller])
    .backgroundImage(
      Setting.backgroundDropBlur > 0 && Setting.backgroundBlurImageSrc.length > 0 ? Setting.backgroundBlurImageSrc :
        Setting.backgroundImageSrc, ImageRepeat.NoRepeat)
    .backgroundImageSize(ImageSize.Cover)
    .backdropBlur(
      Setting.backgroundDropBlur > 0 && Setting.backgroundBlurImageSrc.length === 0 ? Setting.backgroundDropBlur : 0)
    .backgroundImagePosition(Alignment.Center)
  }

  @Builder
  private OrientationSelector() {
    SettingsSegmentButtonItemBuilder({
      symbol: $r('sys.symbol.display'),
      message: $r('app.string.player_controls_orientation'),
      tips: [$r('app.string.player_controls_portrait'), $r('app.string.player_controls_landscape')],
      tabSelectedIndex: this.landscape ? 1 : 0,
      onButtonClick: (index: number): void => {
        this.landscape = index === 1
      }
    })
  }

  @Builder
  private PreviewIcon(id: Binding<PlayerControlId>) {
    SymbolGlyph(playerControlIcon(id.value))
      .fontSize(14)
      .fontColor([Color.White])
      .width(18)
      .height(23)
      .accessibilityText(playerControlLabel(id.value))
  }

  @Builder
  private PreviewTopBar() {
    Row({ space: 3 }) {
      SymbolGlyph($r('sys.symbol.chevron_left'))
        .fontSize(12)
        .fontColor([Color.White])
      if (this.previewLayout.top.pictureInPictureBeforeTitle) {
        this.PreviewIcon(UIUtils.makeBinding<PlayerControlId>(() => PlayerControlId.PICTURE_IN_PICTURE))
      }
      Text($r('app.string.player_controls_preview_title'))
        .layoutWeight(1)
        .fontSize(11)
        .fontColor(Color.White)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Repeat<PlayerControlId>(this.previewLayout.top.pictureInPictureBeforeTitle ?
        this.previewLayout.top.visible.slice(1) : this.previewLayout.top.visible)
        .each((item: RepeatItem<PlayerControlId>) => {
          this.PreviewIcon(UIUtils.makeBinding<PlayerControlId>(() => item.item))
        })
        .key((id: PlayerControlId) => id)
      if (this.previewLayout.top.overflow.length > 0) {
        this.PreviewMoreIcon()
      }
    }
    .width('100%')
    .padding({ left: 10, right: 10 })
  }

  @Builder
  private PreviewBottomBar() {
    Flex({ justifyContent: FlexAlign.SpaceEvenly, alignItems: ItemAlign.Center }) {
      Repeat<PlayerControlId>(this.previewLayout.bottom.visible)
        .each((item: RepeatItem<PlayerControlId>) => {
          this.PreviewIcon(UIUtils.makeBinding<PlayerControlId>(() => item.item))
        })
        .key((id: PlayerControlId) => id)
      if (this.previewLayout.bottom.overflow.length > 0) {
        this.PreviewMoreIcon()
      }
    }
    .width('95%')
    .height(23)
  }

  @Builder
  private PreviewMoreIcon() {
    SymbolGlyph($r('sys.symbol.ellipsis_circle'))
      .fontSize(14)
      .fontColor([Color.White])
      .width(18)
      .height(23)
      .accessibilityText($r('app.string.player_controls_more'))
  }

  @Builder
  private PreviewProgress() {
    Row() {
      Row().width('36%').height('100%').backgroundColor($r('app.color.main_color'))
    }
    .width('90%')
    .height(3)
    .borderRadius(2)
    .backgroundColor('#70FFFFFF')
    .clip(true)
  }

  @Builder
  private Preview() {
    Column({ space: 8 }) {
      this.PreviewTopBar()

      Row() {
        Column({ space: 4 }) {
          if (this.profile.showScreenshot) {
            this.PreviewIcon(UIUtils.makeBinding<PlayerControlId>(() => PlayerControlId.SCREENSHOT))
          }
          if (this.profile.showLock) {
            this.PreviewIcon(UIUtils.makeBinding<PlayerControlId>(() => PlayerControlId.LOCK_SCREEN))
          }
        }
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 10, right: 10 })
      .alignItems(VerticalAlign.Center)
      .justifyContent(this.profile.side === PlayerControlsSide.LEFT ? FlexAlign.Start : FlexAlign.End)

      if (this.landscape) {
        this.PreviewProgress()
        this.PreviewBottomBar()
      } else {
        this.PreviewBottomBar()
        this.PreviewProgress()
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: this.landscape ? 520 : 240 })
    .height(this.landscape ? 180 : 258)
    .padding({ top: 10, bottom: 12 })
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [['#24344C', 0], ['#171C2A', 0.6], ['#11161D', 1]]
    })
    .borderRadius(18)
    .alignSelf(ItemAlign.Center)
  }

  @Builder
  private EditActions() {
    Row({ space: 8 }) {
      Button(this.landscape ? $r('app.string.player_controls_copy_to_portrait') :
        $r('app.string.player_controls_copy_to_landscape'))
        .height(40)
        .layoutWeight(1)
        .fontSize(13)
        .fontColor($r('sys.color.font_primary'))
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .onClick(() => {
          this.copyToOtherOrientation()
        })
      Button($r('app.string.player_controls_restore_default'))
        .height(40)
        .layoutWeight(1)
        .fontSize(13)
        .fontColor($r('sys.color.font_primary'))
        .backgroundColor($r('sys.color.comp_background_tertiary'))
        .enabled(this.customProfile !== undefined)
        .onClick(() => {
          this.setProfile(undefined)
        })
    }
    .width('100%')
  }

  @Builder
  private ControlGroup(top: boolean) {
    Column() {
      Text(top ? $r('app.string.player_controls_top') : $r('app.string.player_controls_bottom'))
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .padding({ top: 12, bottom: 4 })

      Repeat<PlayerControlId>(top ? this.profile.top : this.profile.bottom)
        .each((item: RepeatItem<PlayerControlId>) => {
          this.ControlRow(UIUtils.makeBinding<PlayerControlId>(() => item.item), top)
        })
        .key((id: PlayerControlId) => id)
    }
    .width('100%')
    .padding({ left: 12, right: 8, bottom: 8 })
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.start_window_background_blur'))
  }

  @Builder
  private ControlRow(id: Binding<PlayerControlId>, top: boolean) {
    Row({ space: 5 }) {
      SymbolGlyph(playerControlIcon(id.value))
        .fontSize(19)
        .fontColor([$r('sys.color.font_primary')])
      Text(playerControlLabel(id.value))
        .fontSize(14)
        .fontColor($r('sys.color.font_primary'))
        .maxLines(2)
        .layoutWeight(1)
      if (id.value !== PlayerControlId.PLAY_PAUSE) {
        Button(this.profile.overflow.includes(id.value) ? $r('app.string.player_controls_pin_to_bar') :
          $r('app.string.player_controls_move_to_more'))
          .fontSize(12)
          .height(36)
          .padding({ left: 8, right: 8 })
          .fontColor(this.profile.overflow.includes(id.value) ? $r('app.color.main_color') :
            $r('sys.color.font_primary'))
          .backgroundColor($r('sys.color.comp_background_tertiary'))
          .onClick(() => {
            this.toggleOverflow(id.value)
          })
        this.MoveButton(id, top, -1)
        this.MoveButton(id, top, 1)
      }
    }
    .width('100%')
    .height(46)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private MoveButton(id: Binding<PlayerControlId>, top: boolean, direction: number) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      SymbolGlyph(direction < 0 ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
        .fontSize(13)
        .fontColor([$r('sys.color.font_primary')])
    }
    .width(38)
    .height(38)
    .backgroundColor(Color.Transparent)
    .enabled(this.getMoveTarget(top ? this.profile.top : this.profile.bottom, id.value, direction) >= 0)
    .accessibilityText(
      direction < 0 ? $r('app.string.player_controls_move_up') : $r('app.string.player_controls_move_down'))
    .onClick(() => {
      this.moveControl(id.value, top, direction)
    })
  }

  @Builder
  private SideTools() {
    Column({ space: 4 }) {
      Text($r('app.string.player_controls_side'))
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .padding({ left: 12, top: 12, bottom: 4 })
      SettingsMenuItemBuilder({
        symbol: $r('sys.symbol.arrow_up_left_and_arrow_down_right'),
        message: $r('app.string.player_controls_side_position'),
        list: [$r('app.string.player_controls_side_auto'), $r('app.string.player_controls_side_left'),
          $r('app.string.player_controls_side_right')],
        selected: SIDE_POSITIONS.indexOf(this.profile.side),
        onChange: (index: number): void => {
          if (index >= 0 && index < SIDE_POSITIONS.length) {
            const updated = copyPlayerControlsProfile(this.profile)
            updated.side = SIDE_POSITIONS[index]
            this.setProfile(updated)
          }
        }
      })
      SettingsToggleItemBuilder({
        symbol: playerControlIcon(PlayerControlId.SCREENSHOT),
        message: playerControlLabel(PlayerControlId.SCREENSHOT),
        enable: this.profile.showScreenshot,
        onChange: (checked: boolean): void => {
          const updated = copyPlayerControlsProfile(this.profile)
          updated.showScreenshot = checked
          this.setProfile(updated)
        }
      })
      SettingsToggleItemBuilder({
        symbol: playerControlIcon(PlayerControlId.LOCK_SCREEN),
        message: playerControlLabel(PlayerControlId.LOCK_SCREEN),
        enable: this.profile.showLock,
        onChange: (checked: boolean): void => {
          const updated = copyPlayerControlsProfile(this.profile)
          updated.showLock = checked
          this.setProfile(updated)
        }
      })
    }
    .width('100%')
    .padding({ bottom: 8 })
    .alignItems(HorizontalAlign.Start)
    .borderRadius(16)
    .backgroundColor($r('app.color.start_window_background_blur'))
  }

  private setProfile(profile: PlayerControlsProfile | undefined, landscape: boolean = this.landscape): void {
    const context = PathUtils.appContext
    if (!context) {
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.player_controls_save_failed').id))
      return
    }

    const custom = profile && !isDefaultPlayerControlsProfile(profile) ? profile : undefined
    const current = Setting.playerControlsLayout
    const layout: PlayerControlsLayoutConfig = {
      version: PLAYER_CONTROLS_LAYOUT_VERSION,
      portrait: landscape ? current.portrait : custom,
      landscape: landscape ? custom : current.landscape
    }
    const version = ++layoutSaveVersion
    Setting.playerControlsLayout = layout

    // Keep writes ordered even when the settings page is closed and reopened while a save is running.
    layoutSaveQueue = layoutSaveQueue.then(async () => {
      if (version !== layoutSaveVersion) {
        return
      }
      try {
        await Preferences.savePlayerControlsLayout(context, layout)
      } catch (_) {
        if (version === layoutSaveVersion) {
          Setting.playerControlsLayout = Preferences.getPlayerControlsLayout(context)
          ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.player_controls_save_failed').id))
        }
      }
    })
  }

  private copyToOtherOrientation(): void {
    const profile = this.customProfile
    this.setProfile(profile ? copyPlayerControlsProfile(profile) : undefined, !this.landscape)
  }

  private toggleOverflow(id: PlayerControlId): void {
    const updated = copyPlayerControlsProfile(this.profile)
    updated.overflow = updated.overflow.includes(id) ? updated.overflow.filter(item => item !== id) :
      [...updated.overflow, id]
    this.setProfile(updated)
  }

  private getMoveTarget(ids: PlayerControlId[], id: PlayerControlId, direction: number): number {
    const index = ids.indexOf(id)
    if (index < 0 || id === PlayerControlId.PLAY_PAUSE) {
      return -1
    }

    let target = index + direction
    if (ids[target] === PlayerControlId.PLAY_PAUSE) {
      target += direction
    }
    return target >= 0 && target < ids.length ? target : -1
  }

  private moveControl(id: PlayerControlId, top: boolean, direction: number): void {
    const updated = copyPlayerControlsProfile(this.profile)
    const ids = top ? updated.top : updated.bottom
    const target = this.getMoveTarget(ids, id, direction)
    if (target >= 0) {
      ids[ids.indexOf(id)] = ids[target]
      ids[target] = id
      this.setProfile(updated)
    }
  }
}
