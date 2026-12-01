import { SweetRepeatMode, normalizeRepeatMode } from '../../common/enum/SweetRepeatMode'
import AVSessionUtil from '../../utils/AVSessionUtil'
import ToolsUtil from '../../utils/ToolsUtil'
import VideoOperateUtil from '../../utils/VideoOperateUtil'
import { Binding } from '@kit.ArkUI'
import { LightMaterialModifier } from '../../common/AttributeModifierConfig'

export function getRepeatModeIcon(repeatMode: SweetRepeatMode): Resource {
  switch (normalizeRepeatMode(repeatMode)) {
    case SweetRepeatMode.SINGLE:
      return $r('sys.symbol.repeat_1')
    case SweetRepeatMode.RANDOM:
      return $r('sys.symbol.shuffle')
    case SweetRepeatMode.LIST:
      return $r('sys.symbol.repeat')
    case SweetRepeatMode.SEQUENCE:
      return $r('sys.symbol.order_play')
    default:
      return $r('sys.symbol.order_play')
  }
}

export function getRepeatModeText(repeatMode: SweetRepeatMode): string {
  switch (normalizeRepeatMode(repeatMode)) {
    case SweetRepeatMode.SINGLE:
      return ToolsUtil.getStringResource($r('app.string.repeat_single').id)
    case SweetRepeatMode.RANDOM:
      return ToolsUtil.getStringResource($r('app.string.repeat_shuffle').id)
    case SweetRepeatMode.LIST:
      return ToolsUtil.getStringResource($r('app.string.repeat_list').id)
    case SweetRepeatMode.SEQUENCE:
      return ToolsUtil.getStringResource($r('app.string.repeat_order').id)
    default:
      return ToolsUtil.getStringResource($r('app.string.repeat_list').id)
  }
}

@Builder
export function RepeatModeButtonBuilder(repeatMode: Binding<SweetRepeatMode>, compact: boolean,
  playing: () => boolean, playTime: () => number, onRepeatModeChange: (mode: SweetRepeatMode) => void) {
  if (compact) {
    Button({ type: ButtonType.Circle, stateEffect: false }) {
      SymbolGlyph(getRepeatModeIcon(repeatMode.value))
        .fontSize(21)
        .fontColor([Color.White])
    }
    .width(40)
    .height(40)
    .backgroundColor(Color.Transparent)
    .onClick(() => switchRepeatMode(repeatMode.value, playing, playTime, onRepeatModeChange))
  } else {
    Row({ space: 10 }) {
      SymbolGlyph(getRepeatModeIcon(repeatMode.value))
        .fontSize(22)
        .fontColor([$r('app.color.text_color')])
      Text(getRepeatModeText(repeatMode.value))
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_color'))
    }
    .width('100%')
    .height(48)
    .padding({ left: 16, right: 16 })
    .borderRadius(12)
    .backgroundColor($r('app.color.list_item_background'))
    .margin({ top: 6, bottom: 6 })
    .onClick(() => switchRepeatMode(repeatMode.value, playing, playTime, onRepeatModeChange))
    .clickEffect({ level: ClickEffectLevel.MIDDLE, scale: 0.96 })
    .attributeModifier(new LightMaterialModifier())
  }
}

function switchRepeatMode(currentMode: SweetRepeatMode, playing: () => boolean, playTime: () => number,
  onRepeatModeChange: (mode: SweetRepeatMode) => void): void {
  const repeatMode = VideoOperateUtil.getRepeatMode(currentMode)
  onRepeatModeChange(repeatMode)
  AVSessionUtil.updatePlaybackSessionState(playing(), playTime(), repeatMode)
  ToolsUtil.showToast(getRepeatModeText(repeatMode), ToolsUtil.TOAST_SHORT_MS)
}
