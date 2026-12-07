import { Binding } from '@kit.ArkUI'
import { ButtonFancyModifier, SymbolGlyphFancyModifier } from '../../common/AttributeModifierConfig'
import type { PlayerControllerInterface } from '../../controller/PlayerControllerFactory'
import { XAnimation } from '../../utils/AnimationUtil'

@Builder
export function LockVideoBarBuilder(player: Binding<PlayerControllerInterface>, buttonsOnLeft: Binding<boolean>,
  foldHoverPlayback: Binding<boolean>, showScreenshot: Binding<boolean>, showLock: Binding<boolean>,
  onLockClick: () => void, onCaptureScreen: () => void) {
  Column({ space: 12 }) {
    if (showScreenshot.value) {
      Button({ type: ButtonType.Circle, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.camera'))
          .fontSize(27)
          .fontColor([$r('app.color.main_color')])
          .opacity(0.8)
      }
      .attributeModifier(new ButtonFancyModifier(40, 40))
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        onCaptureScreen()
      })
    }

    if (showLock.value || player.value.isLock) {
      Button({ type: ButtonType.Circle, stateEffect: false }) {
        SymbolGlyph(player.value.isLock ? $r('sys.symbol.lock_fill') : $r('sys.symbol.lock_open_fill'))
          .fontWeight(FontWeight.Bold)
          .attributeModifier(new SymbolGlyphFancyModifier(23, '', ''))
          .fontColor([$r('app.color.main_color')])
          .opacity(0.8)
      }
      .attributeModifier(new ButtonFancyModifier(40, 40))
      .backgroundColor(Color.Transparent)
      .aspectRatio(1)
      .margin({ top: showScreenshot.value ? 20 : 0 })
      .onClick(() => {
        onLockClick()
      })
    }
  }
  .position({
    bottom: foldHoverPlayback.value ? '32%' : player.value.screenHeight / 2 - 40,
    left: buttonsOnLeft.value ? 40 : player.value.screenWidth - 80
  })
  .transition(TransitionEffect.translate({ x: buttonsOnLeft.value ? -80 : 80 })
    .combine(TransitionEffect.OPACITY)
    .animation(XAnimation.getAnimationCurve()))
  .zIndex(100)
}
