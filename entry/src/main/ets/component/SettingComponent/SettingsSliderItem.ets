import {
  SettingsItemModifier,
  SettingsTitleModifier,
  SymbolGlyphFancyModifier
} from '../../common/AttributeModifierConfig'
import TimeUtil from '../../utils/TimeUtil'

interface SettingsSliderItemParams {
  symbol?: Resource
  message: ResourceStr
  tag?: ResourceStr
  selected: number
  textSliderMode?: boolean
  min?: number
  max?: number
  zeroText?: ResourceStr
  valueSuffix?: ResourceStr
  onChangeComplete?: (value: number) => void
  onChange?: (value: number) => void
}

@Builder
export function SettingsSliderItemBuilder($$: SettingsSliderItemParams) {
  Row() {
    Row({ space: 12 }) {
      SymbolGlyph($$.symbol)
        .attributeModifier(new SymbolGlyphFancyModifier(22, '', ''))
      Text(getDisplayText($$))
        .attributeModifier(new SettingsTitleModifier())
        .constraintSize({ maxWidth: 160 })
      if ($$.tag) {
        Text($$.tag)
          .fontSize(12)
          .fontColor(Color.White)
          .backgroundColor($r('app.color.main_color'))
          .borderRadius(6)
          .padding({
            left: 4,
            right: 4,
            top: 1,
            bottom: 1
          })
      }
    }

    Slider({
      value: $$.selected,
      min: $$.min ?? 0,
      max: $$.max ?? 300,
      style: SliderStyle.InSet
    })
      .onChange((value) => {
        $$.onChange?.(value)
      })
      .onTouch((event) => {
        if (event.type == TouchType.Up) {
          $$.onChangeComplete?.($$.selected)
        }
      })
      .selectedColor($r('app.color.main_color'))
      .layoutWeight(1)
      .enableHapticFeedback(true)
  }
  .justifyContent(FlexAlign.SpaceBetween)
  .alignItems(VerticalAlign.Center)
  .width('100%')
  .align(Alignment.Center)
  .backgroundColor($r('app.color.start_window_background_blur'))
  .height(65)
  .attributeModifier(new SettingsItemModifier())
}

function getDisplayText(params: SettingsSliderItemParams): ResourceStr {
  if (params.textSliderMode) {
    const timeText = params.selected === 0 ? (params.zeroText ?? '关闭') : TimeUtil.convertSSToMMSS(params.selected);
    return `${params.message}：${timeText}`;
  }
  if (typeof params.valueSuffix === 'string' && params.valueSuffix.length > 0) {
    const valueText = params.selected === 0 ? (params.zeroText ?? '关闭') : `${params.selected}${params.valueSuffix}`;
    return `${params.message}：${valueText}`;
  }
  return params.message;
}
