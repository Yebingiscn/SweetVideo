import {
  SettingsItemModifier,
  SettingsTitleModifier,
  SymbolGlyphFancyModifier
} from '../../common/AttributeModifierConfig'
import ToolsUtil from '../../utils/ToolsUtil'
import { uiMaterial } from '@kit.ArkUI'

interface SettingsToggleItemParams {
  symbol?: Resource
  message: ResourceStr
  tag?: ResourceStr
  symbol1?: Resource
  enable: boolean
  itemEnabled?: boolean
  onChange: (checked: boolean) => void
}

@Builder
export function SettingsToggleItemBuilder($$: SettingsToggleItemParams) {
  Row() {
    Row({ space: 10 }) {
      SymbolGlyph($$.enable && $$.symbol1 ? $$.symbol1 : $$.symbol)
        .attributeModifier(new SymbolGlyphFancyModifier(22, '', ''))
        .symbolEffect(new ReplaceSymbolEffect(EffectScope.WHOLE), Number($$.enable))
      Text($$.message)
        .attributeModifier(new SettingsTitleModifier())
        .textOverflow({ overflow: TextOverflow.MARQUEE })
        .constraintSize({ maxWidth: $$.tag ? '70%' : '100%' })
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
    }.layoutWeight(1)

    Toggle({ type: ToggleType.Switch, isOn: $$.enable })
      .onChange((checked: boolean) => {
        if (checked === $$.enable) {
          return
        }
        $$.onChange(checked)
      })
      .enabled(($$.itemEnabled ?? true))
      .selectedColor($r('app.color.main_color'))
      .width(45)
      .height(27)
      .flexShrink(0)
      .systemMaterial(new uiMaterial.Material())
  }
  .justifyContent(FlexAlign.SpaceBetween)
  .alignItems(VerticalAlign.Center)
  .width('100%')
  .align(Alignment.Center)
  .attributeModifier(new SettingsItemModifier())
  .height(55)
  .onClick(() => {
    if (!($$.itemEnabled ?? true)) {
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.vip_feature_only').id))
    }
  })
}
