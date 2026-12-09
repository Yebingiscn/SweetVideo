import { ButtonFancyModifier } from '../../common/AttributeModifierConfig'
import { SCREEN_EXTEND_LIST } from '../../common/Constants'
import type { PlayerControllerInterface } from '../../controller/PlayerControllerFactory'
import VideoInfoUtil from '../../utils/VideoInfoUtil'
import ToolsUtil from '../../utils/ToolsUtil'
import { HiCar } from '../../utils/HiCarUtil'
import HiCarLayout from '../../utils/HiCarLayout'
import { Binding, uiMaterial } from '@kit.ArkUI'
import { MaterialCapability } from '../../common/MaterialCapability'
import { PlayerControlId, PlayerControlsTopBarLayout } from '../../utils/PlayerControlsLayout'
import { playerControlLabel } from './PlayerControlPresentation'
import {
  PlayerControlButtonIcon, PlayerControlGlyph, PlayerControlOverflowOverlays, PlayerControlOverflowValue,
  playerControlOverflowOptions
} from './PlayerControlOverflow'

const MORE_OVERLAY = 'top-controls-more'

@ComponentV2
export struct VideoTopComponent {
  @Require @Param player: PlayerControllerInterface
  @Param titleOverride: string | undefined = undefined
  @Param isAnySubtitleActive: boolean = false
  @Param lockRotation: boolean = false
  @Param keyboardSubtitleMenuVisible: boolean = false
  @Param controlsLayout: PlayerControlsTopBarLayout | undefined = undefined
  @Local moreVisible: boolean = false
  @Local moreAppeared: boolean = false
  private openedMoreForSubtitle: boolean = false
  private overflowOverlays: PlayerControlOverflowOverlays = new PlayerControlOverflowOverlays()
  // ArkUI wraps menu content passed through @BuilderParam for the native bindMenu API.
  @BuilderParam audioTrackMenuBuilder: () => void
  @BuilderParam videoTrackMenuBuilder: () => void
  @BuilderParam subtitlePanelComponent: () => void
  @BuilderParam danmakuMenuBuilder: () => void
  @BuilderParam chapterMenuBuilder: () => void
  @BuilderParam aspectMenuBuilder: () => void
  @Event onLockRotationClick: () => Promise<void> = async () => {}
  @Event onKeyboardSubtitleMenuChange: (visible: boolean) => void = () => {}
  @Event onControlsOverlay: (name: string, visible: boolean) => void = () => {}
  @Event onExitVideoClick: () => void = () => {}
  @Event pipStateChange: () => void = () => {}

  aboutToAppear(): void {
    this.syncOverflow()
  }

  aboutToDisappear(): void {
    this.onOverflowDisappear()
  }

  @Monitor('keyboardSubtitleMenuVisible', 'controlsLayout')
  syncOverflow(): void {
    const overflow = this.controlsLayout?.overflow
    if (!overflow || overflow.length === 0) {
      this.onOverflowDisappear()
      return
    }
    if (this.keyboardSubtitleMenuVisible && overflow.includes(PlayerControlId.SUBTITLES) && !this.moreVisible) {
      this.openedMoreForSubtitle = true
      this.moreVisible = true
    }
  }

  private onOverflowDisappear(): void {
    this.moreVisible = false
    this.moreAppeared = false
    this.openedMoreForSubtitle = false
    this.overflowOverlays.clear(this.onControlsOverlay)
    if (this.keyboardSubtitleMenuVisible && this.controlsLayout?.overflow.includes(PlayerControlId.SUBTITLES)) {
      this.onKeyboardSubtitleMenuChange(false)
    }
  }

  private updateControlOverlay(name: string, open: boolean, inOverflow: boolean): void {
    if (inOverflow) {
      this.overflowOverlays.update('overflow-' + name, open, this.onControlsOverlay)
    } else {
      this.onControlsOverlay(name, open)
    }
  }

  build() {
    if (HiCar.enabled) {
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
        this.TopControls()
      }
      .padding({ left: 8, right: 8 })
      .width(Math.min(336, HiCarLayout.controlWidth(this.player.screenWidth - HiCar.leftInset - HiCar.rightInset)))
    } else {
      Row({ space: 8 }) {
        if (this.controlsLayout) {
          this.ExitButton()
          if (this.controlsLayout.pictureInPictureBeforeTitle) {
            this.PictureInPictureButton(false)
          }
          this.VideoTitle()

          Repeat<PlayerControlId>(this.controlsLayout.pictureInPictureBeforeTitle ?
            this.controlsLayout.visible.slice(1) : this.controlsLayout.visible)
            .each((item: RepeatItem<PlayerControlId>) => this.ControlButton(item.item, false))
            .key((item: PlayerControlId) => item.toString())

          if (this.controlsLayout.overflow.length > 0) {
            this.MoreButton()
          }
        } else {
          this.TopControls()
        }
      }
      .padding({ left: 8, right: 8 })
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
  }

  @Builder
  TopControls() {
    this.ExitButton()
    this.PictureInPictureButton(false)
    this.VideoTitle()
    this.DanmakuButton(false)
    this.SubtitleButton(false)
    if (this.player.videoTracks.tracks.length > 1) {
      this.VideoTrackButton(false)
    }
    this.AudioTrackButton(false)
    if (this.player.hasChapterSupport() && this.player.chapterList.length > 0) {
      this.ChaptersButton(false)
    }
    if (this.player.screenWidth > this.player.screenHeight) {
      this.AspectButton(false)
    }
    this.RotationLockButton(false)
  }

  @Builder
  MoreButton() {
    Button({ type: ButtonType.Circle, stateEffect: false }) {
      PlayerControlGlyph($r('sys.symbol.ellipsis_circle'), false)
    }
    .attributeModifier(new ButtonFancyModifier(40, 40))
    .backgroundColor(Color.Transparent)
    .accessibilityText($r('app.string.player_controls_more'))
    .onClick(() => {
      this.moreVisible = true
    })
    .bindSheet(this.moreVisible, this.OverflowControls(), playerControlOverflowOptions(
      (): void => this.overflowOverlays.update(MORE_OVERLAY, true, this.onControlsOverlay),
      (): void => this.onOverflowDisappear(),
      (): void => {
        this.moreAppeared = this.moreVisible
      }
    ))
  }

  @Builder
  OverflowControls() {
    Scroll() {
      Column({ space: 4 }) {
        Repeat<PlayerControlId>(this.controlsLayout?.overflow ?? [])
          .each((item: RepeatItem<PlayerControlId>) => this.ControlButton(item.item, true))
          .key((item: PlayerControlId) => item.toString())
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 16 })
    }
    .width('100%')
    .constraintSize({ maxHeight: Math.max(100, Math.min(392, this.player.screenHeight * 0.6)) })
  }

  @Builder
  ControlButton(id: PlayerControlId, inOverflow: boolean) {
    if (id === PlayerControlId.PICTURE_IN_PICTURE) {
      this.PictureInPictureButton(inOverflow)
    } else if (id === PlayerControlId.DANMAKU) {
      this.DanmakuButton(inOverflow)
    } else if (id === PlayerControlId.SUBTITLES) {
      this.SubtitleButton(inOverflow)
    } else if (id === PlayerControlId.VIDEO_TRACK) {
      this.VideoTrackButton(inOverflow)
    } else if (id === PlayerControlId.AUDIO_TRACK) {
      this.AudioTrackButton(inOverflow)
    } else if (id === PlayerControlId.CHAPTERS) {
      this.ChaptersButton(inOverflow)
    } else if (id === PlayerControlId.ASPECT) {
      this.AspectButton(inOverflow)
    } else if (id === PlayerControlId.ROTATION_LOCK) {
      this.RotationLockButton(inOverflow)
    }
  }

  @Builder
  ExitButton() {
    Button({ type: ButtonType.Circle, stateEffect: false }) {
      PlayerControlGlyph($r('sys.symbol.chevron_left'), false)
    }
    .attributeModifier(new ButtonFancyModifier(40, 40))
    .backgroundColor(Color.Transparent)
    .onClick(() => {
      this.onExitVideoClick()
    })
  }

  @Builder
  VideoTitle() {
    Text(VideoInfoUtil.getVideoTitle(this.titleOverride ?? this.player.nowPlaying?.title,
      this.player.nowPlaying?.format ?? ''))
      .fontSize(23)
      .fontWeight(FontWeight.Medium)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.MARQUEE })
      .fontColor($r('sys.color.white'))
      .opacity(0.8)
      .layoutWeight(HiCar.enabled ? 0 : 1)
      .width(HiCar.enabled ?
        Math.min(160, HiCarLayout.controlWidth(this.player.screenWidth - HiCar.leftInset - HiCar.rightInset)) :
        undefined)
  }

  @Builder
  PictureInPictureButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      PlayerControlButtonIcon($r('sys.symbol.rectangle_portrait_filled_on_rectangle_portrait'),
        PlayerControlId.PICTURE_IN_PICTURE, inOverflow)
    }
    .attributeModifier(new ButtonFancyModifier(inOverflow ? '100%' : 40, 40))
    .backgroundColor(Color.Transparent)
    .accessibilityText(playerControlLabel(PlayerControlId.PICTURE_IN_PICTURE))
    .onClick(() => {
      if (inOverflow) {
        this.moreVisible = false
      }
      this.pipStateChange()
    })
  }

  @Builder
  DanmakuButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      PlayerControlButtonIcon($r('sys.symbol.barrage_setting'), PlayerControlId.DANMAKU, inOverflow)
    }
    .attributeModifier(new ButtonFancyModifier(inOverflow ? '100%' : 40, 40))
    .backgroundColor(Color.Transparent)
    .accessibilityText(playerControlLabel(PlayerControlId.DANMAKU))
    .bindMenu(this.danmakuMenuBuilder, {
      onWillAppear: () => this.updateControlOverlay('danmaku-menu', true, inOverflow),
      onDidDisappear: () => this.updateControlOverlay('danmaku-menu', false, inOverflow),
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THICK
      }) : undefined
    })
  }

  @Builder
  SubtitleButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      PlayerControlButtonIcon(this.isAnySubtitleActive ? $r('sys.symbol.textformat_size_square_fill') :
        $r('sys.symbol.textformat_size_square'), PlayerControlId.SUBTITLES, inOverflow)
    }
    .attributeModifier(new ButtonFancyModifier(inOverflow ? '100%' : 40, 40))
    .backgroundColor(Color.Transparent)
    .accessibilityText(playerControlLabel(PlayerControlId.SUBTITLES))
    .onClick(() => this.onKeyboardSubtitleMenuChange(!this.keyboardSubtitleMenuVisible))
    .bindMenu(this.keyboardSubtitleMenuVisible && (!inOverflow || this.moreAppeared), this.subtitlePanelComponent, {
      onWillAppear: () => this.updateControlOverlay('subtitle-menu', true, inOverflow),
      onDidDisappear: () => {
        this.onKeyboardSubtitleMenuChange(false)
        this.updateControlOverlay('subtitle-menu', false, inOverflow)
        if (inOverflow && this.openedMoreForSubtitle) {
          this.moreVisible = false
        }
      },
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THICK
      }) : undefined
    })
  }

  @Builder
  VideoTrackButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      PlayerControlButtonIcon($r('sys.symbol.video'), PlayerControlId.VIDEO_TRACK, inOverflow)
    }
    .attributeModifier(new ButtonFancyModifier(inOverflow ? '100%' : 40, 40))
    .backgroundColor(Color.Transparent)
    .accessibilityText(playerControlLabel(PlayerControlId.VIDEO_TRACK))
    .bindMenu(this.videoTrackMenuBuilder, {
      onWillAppear: () => {
        this.updateControlOverlay('video-track-menu', true, inOverflow)
        const player = this.player
        player.videoTracks.refresh().catch(() => {
          if (this.player === player) {
            ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.video_tracks_read_failed').id))
          }
        })
      },
      onDidDisappear: () => this.updateControlOverlay('video-track-menu', false, inOverflow),
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THICK
      }) : undefined
    })
  }

  @Builder
  AudioTrackButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      PlayerControlButtonIcon($r('sys.symbol.opticaldisc'), PlayerControlId.AUDIO_TRACK, inOverflow)
    }
    .attributeModifier(new ButtonFancyModifier(inOverflow ? '100%' : 40, 40))
    .backgroundColor(Color.Transparent)
    .accessibilityText(playerControlLabel(PlayerControlId.AUDIO_TRACK))
    .bindMenu(this.audioTrackMenuBuilder,
      {
        onWillAppear: () => this.updateControlOverlay('audio-menu', true, inOverflow),
        onDidDisappear: () => this.updateControlOverlay('audio-menu', false, inOverflow),
        systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.THICK
        }) : undefined
      })
  }

  @Builder
  ChaptersButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      PlayerControlButtonIcon($r('sys.symbol.list_bullet'), PlayerControlId.CHAPTERS, inOverflow)
    }
    .attributeModifier(new ButtonFancyModifier(inOverflow ? '100%' : 40, 40))
    .backgroundColor(Color.Transparent)
    .accessibilityText(playerControlLabel(PlayerControlId.CHAPTERS))
    .bindMenu(this.chapterMenuBuilder,
      {
        onWillAppear: () => this.updateControlOverlay('chapter-menu', true, inOverflow),
        onDidDisappear: () => this.updateControlOverlay('chapter-menu', false, inOverflow),
        systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.THICK
        }) : undefined
      })
  }

  @Builder
  AspectButton(inOverflow: boolean) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      if (inOverflow) {
        PlayerControlOverflowValue(PlayerControlId.ASPECT,
          this.player.selectedText?.startsWith('自定义比例:') ? '自定义比例' : this.player.selectedText)
      } else {
        Text(this.player.selectedText?.startsWith('自定义比例:') ? '自定义比例' : this.player.selectedText)
          .fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('sys.color.white'))
      }
    }
    .attributeModifier(new ButtonFancyModifier(inOverflow ? '100%' : 80, 40))
    .backgroundColor(Color.Transparent)
    .accessibilityText(playerControlLabel(PlayerControlId.ASPECT))
    .bindMenu(this.aspectMenuBuilder, {
      onWillAppear: () => this.updateControlOverlay('aspect-menu', true, inOverflow),
      onDidDisappear: () => this.updateControlOverlay('aspect-menu', false, inOverflow),
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THICK
      }) : undefined
    })
  }

  @Builder
  RotationLockButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      if (this.lockRotation) {
        PlayerControlButtonIcon($r('sys.symbol.lock_fill'), PlayerControlId.ROTATION_LOCK, inOverflow)
      } else {
        PlayerControlButtonIcon($r('sys.symbol.rotate_left'), PlayerControlId.ROTATION_LOCK, inOverflow)
      }
    }
    .attributeModifier(new ButtonFancyModifier(inOverflow ? '100%' : 35, 40))
    .backgroundColor(Color.Transparent)
    .accessibilityText(playerControlLabel(PlayerControlId.ROTATION_LOCK))
    .onClick(async () => {
      if (inOverflow) {
        this.moreVisible = false
      }
      await this.onLockRotationClick()
    })
  }
}

@Builder
export function VideoAspectMenuBuilder(selectedText: Binding<string | undefined>, onSelect: (text: string) => void) {
  Menu() {
    Repeat<SelectOption>(SCREEN_EXTEND_LIST)
      .each((option: RepeatItem<SelectOption>) => {
        MenuItem({ content: option.item.value })
          .contentFontColor(isAspectRatioSelected(selectedText.value, option.item.value as string) ? $r('sys.color.white') :
            $r('app.color.text_color'))
          .height(40)
          .backgroundColor(isAspectRatioSelected(selectedText.value, option.item.value as string) ? $r('app.color.main_color') :
            Color.Transparent)
          .borderRadius(16)
          .onClick(() => {
            onSelect(option.item.value as string)
          })
      })
      .key((option: SelectOption) => option.value as string)
  }
}

function isAspectRatioSelected(selected: string | undefined, text: string): boolean {
  return selected === text || (text === VideoInfoUtil.screenExtendMap[4] &&
    selected?.startsWith('自定义比例:') === true)
}
