import type { PlayerControllerInterface } from '../../controller/PlayerControllerFactory'
import AVSessionUtil from '../../utils/AVSessionUtil'
import ToolsUtil from '../../utils/ToolsUtil'
import { AVCastPicker, AVCastPickerState } from '@kit.AVSessionKit'
import { HiCar } from '../../utils/HiCarUtil'
import HiCarLayout from '../../utils/HiCarLayout'
import { MaterialCapability } from '../../common/MaterialCapability'
import { uiMaterial } from '@kit.ArkUI'
import { PlayerControlId, PlayerControlsBarLayout } from '../../utils/PlayerControlsLayout'
import { playerControlLabel } from './PlayerControlPresentation'
import {
  PlayerControlButtonIcon, PlayerControlGlyph, PlayerControlOverflowOverlays, PlayerControlOverflowValue,
  playerControlOverflowOptions
} from './PlayerControlOverflow'

const MORE_OVERLAY = 'bottom-controls-more'

@ComponentV2
export struct VideoButtonsComponent {
  @Param sideBarStatusTmp: Visibility = Visibility.Hidden
  @Local _sideBarStatusTmp: Visibility = Visibility.Hidden
  @Param sideBarStatus: boolean = false
  @Local _sideBarStatus: boolean = false
  @BuilderParam AVCastPickerBuilderBridge: () => void
  @BuilderParam videoSettingBuilder: () => void
  @BuilderParam playbackSpeedMenu: () => void
  @Require @Param player: PlayerControllerInterface
  @Param controlsLayout: PlayerControlsBarLayout | undefined = undefined
  @Local moreVisible: boolean = false
  private overflowOverlays: PlayerControlOverflowOverlays = new PlayerControlOverflowOverlays()
  @Event onScreenRotationOrFullScreenClick: () => Promise<void> = async () => {
  }
  @Event onControlsOverlay: (name: string, visible: boolean) => void = () => {
  }
  @Event onSideBarStatusTmpChange: (v: Visibility) => void = () => {
  }
  @Event onSideBarStatusChange: (v: boolean) => void = () => {
  }

  aboutToAppear(): void {
    this._sideBarStatusTmp = this.sideBarStatusTmp
    this._sideBarStatus = this.sideBarStatus
  }

  @Monitor('sideBarStatusTmp')
  onSideBarStatusTmpMonitor() {
    this._sideBarStatusTmp = this.sideBarStatusTmp
  }

  @Monitor('sideBarStatus')
  onSideBarStatusMonitor() {
    this._sideBarStatus = this.sideBarStatus
  }

  @Event onTogglePlaybackClick: () => void = () => {
  }
  @Event onPlayPreviousVideoClick: () => void = () => {
  }
  @Event onPlayNextVideoClick: () => void = () => {
  }
  @Event onSideBaClose: () => void = () => {
  }

  aboutToDisappear(): void {
    this.onOverflowDisappear()
  }

  @Monitor('controlsLayout')
  syncOverflow(): void {
    if (!this.controlsLayout || this.controlsLayout.overflow.length === 0 || HiCar.enabled) {
      this.onOverflowDisappear()
    }
  }

  private onOverflowDisappear(): void {
    this.moreVisible = false
    this.overflowOverlays.clear(this.onControlsOverlay)
  }

  private updateControlOverlay(name: string, open: boolean, inOverflow: boolean): void {
    if (inOverflow) {
      this.overflowOverlays.update('overflow-' + name, open, this.onControlsOverlay)
    } else {
      this.onControlsOverlay(name, open)
    }
  }

  build() {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: HiCar.enabled ? FlexAlign.Start : FlexAlign.SpaceEvenly }) {
      if (this.controlsLayout && !HiCar.enabled) {
        Repeat<PlayerControlId>(this.controlsLayout.visible)
          .each((item: RepeatItem<PlayerControlId>) => {
            this.ControlButton(item.item, false)
          })
          .key((item: PlayerControlId) => item.toString())

        if (this.controlsLayout.overflow.length > 0) {
          this.MoreButton()
        }
      } else {
        this.PreviousButton(false)
        this.PlayPauseButton()
        this.NextButton(false)
        this.CastPicker(false)
        this.SettingsButton(false)
        this.SpeedButton(false)
        this.PlaylistButton(false)
        this.RotateButton(false)
      }
    }
    .width(HiCar.enabled ? HiCarLayout.buttonWidth(this.player.screenWidth - HiCar.leftInset - HiCar.rightInset) : '95%')
  }

  @Builder
  ControlButton(id: PlayerControlId, inOverflow: boolean) {
    if (id === PlayerControlId.PREVIOUS) {
      this.PreviousButton(inOverflow)
    } else if (id === PlayerControlId.PLAY_PAUSE) {
      this.PlayPauseButton()
    } else if (id === PlayerControlId.NEXT) {
      this.NextButton(inOverflow)
    } else if (id === PlayerControlId.CAST) {
      this.CastPicker(inOverflow)
    } else if (id === PlayerControlId.SETTINGS) {
      this.SettingsButton(inOverflow)
    } else if (id === PlayerControlId.SPEED) {
      this.SpeedButton(inOverflow)
    } else if (id === PlayerControlId.PLAYLIST) {
      this.PlaylistButton(inOverflow)
    } else if (id === PlayerControlId.ROTATE) {
      this.RotateButton(inOverflow)
    }
  }

  @Builder
  MoreButton() {
    Button({ type: ButtonType.Circle, stateEffect: false }) {
      PlayerControlGlyph($r('sys.symbol.ellipsis_circle'), false)
    }
    .playbackControlButton(false)
    .accessibilityText($r('app.string.player_controls_more'))
    .onClick(() => {
      this.moreVisible = true
    })
    .bindSheet(this.moreVisible, this.OverflowControls(), playerControlOverflowOptions(
      (): void => this.overflowOverlays.update(MORE_OVERLAY, true, this.onControlsOverlay),
      (): void => this.onOverflowDisappear()
    ))
  }

  @Builder
  OverflowControls() {
    Scroll() {
      Column({ space: 4 }) {
        Repeat<PlayerControlId>(this.controlsLayout?.overflow ?? [])
          .each((item: RepeatItem<PlayerControlId>) => {
            this.ControlButton(item.item, true)
          })
          .key((item: PlayerControlId) => item.toString())
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 16 })
    }
    .width('100%')
    .constraintSize({ maxHeight: Math.max(100, Math.min(392, this.player.screenHeight * 0.6)) })
  }

  @Builder
  PreviousButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      PlayerControlButtonIcon($r('sys.symbol.backward_end_fill'), PlayerControlId.PREVIOUS, inOverflow)
    }
    .playbackControlButton(inOverflow)
    .accessibilityText($r('app.string.hicar_previous'))
    .onClick(() => {
      if (inOverflow) {
        this.moreVisible = false
      }
      this.onPlayPreviousVideoClick()
    })
  }

  @Builder
  PlayPauseButton() {
    Button({ type: ButtonType.Circle, stateEffect: false }) {
      if (this.player.playing) {
        PlayerControlGlyph($r('sys.symbol.pause_fill'), false)
      } else {
        PlayerControlGlyph($r('sys.symbol.play_fill'), false)
      }
    }
    .playbackControlButton(false)
    .accessibilityText(this.player.playing ? $r('app.string.hicar_pause') : $r('app.string.hicar_play'))
    .onClick(() => {
      ToolsUtil.startVibration()
      this.onTogglePlaybackClick()
    })
    .defaultFocus(true)
  }

  @Builder
  NextButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      PlayerControlButtonIcon($r('sys.symbol.forward_end_fill'), PlayerControlId.NEXT, inOverflow)
    }
    .playbackControlButton(inOverflow)
    .accessibilityText($r('app.string.hicar_next'))
    .onClick(() => {
      if (inOverflow) {
        this.moreVisible = false
      }
      this.onPlayNextVideoClick()
    })
  }

  @Builder
  CastPicker(inOverflow: boolean) {
    AVCastPicker({
      normalColor: Color.White,
      onStateChange: (state: AVCastPickerState) => {
        AVSessionUtil.castOnStateChange(state)
        this.updateControlOverlay('cast-picker', state === AVCastPickerState.STATE_APPEARING, inOverflow)
      },
      customPicker: () => this.CastPickerContent(inOverflow)
    })
    .width(inOverflow ? '100%' : 40)
    .height(40)
    .accessibilityText(playerControlLabel(PlayerControlId.CAST))
    .margin({ left: HiCar.enabled ? 8 : 0, right: HiCar.enabled ? 8 : 0, bottom: HiCar.enabled ? 4 : 0 })
    .flexShrink(0)
    .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.8 })
  }

  @Builder
  CastPickerContent(inOverflow: boolean) {
    if (inOverflow) {
      PlayerControlButtonIcon($r('sys.symbol.dot_radiowaves_left_and_right'), PlayerControlId.CAST, true)
    } else {
      this.AVCastPickerBuilderBridge()
    }
  }

  @Builder
  SettingsButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      PlayerControlButtonIcon($r('sys.symbol.gearshape'), PlayerControlId.SETTINGS, inOverflow)
    }
    .playbackControlButton(inOverflow)
    .accessibilityText(playerControlLabel(PlayerControlId.SETTINGS))
    .bindMenu(this.videoSettingBuilder, {
      onWillAppear: () => this.updateControlOverlay('settings-menu', true, inOverflow),
      onDidDisappear: () => this.updateControlOverlay('settings-menu', false, inOverflow),
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THICK
      }) : undefined
    })
  }

  @Builder
  SpeedButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      if (inOverflow) {
        PlayerControlOverflowValue(PlayerControlId.SPEED, `${this.player.speed}x`)
      } else {
        Text(`${this.player.speed}x`)
          .fontSize(15)
          .fontColor($r('sys.color.white'))
          .maxLines(1)
          .padding(5)
          .opacity(0.9)
          .textShadow({ color: Color.Black, type: ShadowType.BLUR, radius: 3 })
      }
    }
    .playbackControlButton(inOverflow)
    .accessibilityText(playerControlLabel(PlayerControlId.SPEED))
    .bindMenu(this.playbackSpeedMenu, {
      onWillAppear: () => this.updateControlOverlay('speed-menu', true, inOverflow),
      onDidDisappear: () => this.updateControlOverlay('speed-menu', false, inOverflow),
      systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THICK
      }) : undefined
    })
  }

  @Builder
  PlaylistButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      PlayerControlButtonIcon($r('sys.symbol.music_note_list'), PlayerControlId.PLAYLIST, inOverflow)
    }
    .playbackControlButton(inOverflow)
    .accessibilityText($r('app.string.hicar_playlist'))
    .onClick(() => {
      if (inOverflow) {
        this.moreVisible = false
      }
      if (this._sideBarStatus) {
        this.onSideBaClose()
      } else {
        this._sideBarStatusTmp = Visibility.Visible
        this.onSideBarStatusTmpChange(Visibility.Visible)
        this._sideBarStatus = true
        this.onSideBarStatusChange(true)
      }
    })
  }

  @Builder
  RotateButton(inOverflow: boolean) {
    Button({ type: inOverflow ? ButtonType.Normal : ButtonType.Circle, stateEffect: false }) {
      PlayerControlButtonIcon($r('sys.symbol.fullscreen'), PlayerControlId.ROTATE, inOverflow)
    }
    .playbackControlButton(inOverflow)
    .accessibilityText(playerControlLabel(PlayerControlId.ROTATE))
    .onClick(async () => {
      if (inOverflow) {
        this.moreVisible = false
      }
      await this.onScreenRotationOrFullScreenClick()
    })
  }
}

// The generated extension is called without the component receiver required by attributeModifier.
@Extend(Button)
function playbackControlButton(inOverflow: boolean) {
  .width(inOverflow ? '100%' : 40)
  .height(40)
  .borderRadius(16)
  .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.8 })
  .backgroundColor(Color.Transparent)
  .margin({ left: HiCar.enabled ? 8 : 0, right: HiCar.enabled ? 8 : 0, bottom: HiCar.enabled ? 4 : 0 })
  .flexShrink(0)
}
