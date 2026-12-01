import {
  CapsuleSegmentButtonV2,
  ColorMetrics,
  SegmentButtonV2ItemOptions,
  SegmentButtonV2Items,
  uiMaterial
} from '@kit.ArkUI'
import { salmonLogger } from 'salmonlogger'
import {
  SettingsItemModifier,
  SettingsTitleModifier,
  SymbolGlyphFancyModifier
} from '../../common/AttributeModifierConfig'
import ToolsUtil from '../../utils/ToolsUtil'

const TAG = 'SettingsSegmentButtonItem'

interface SettingsSegmentButtonItemParams {
  symbol?: Resource
  message: ResourceStr
  tag?: ResourceStr
  tips: ResourceStr[]
  tabSelectedIndex: number
  itemEnabled?: boolean
  onButtonClick: (index: number) => void
}

@Builder
export function SettingsSegmentButtonItemBuilder($$: SettingsSegmentButtonItemParams) {
  Column({ space: 10 }) {
    // 标题行
    Row({ space: 10 }) {
      SymbolGlyph($$.symbol)
        .attributeModifier(new SymbolGlyphFancyModifier(22, '', ''))
        .symbolEffect(new ReplaceSymbolEffect(EffectScope.WHOLE))
      Text($$.message)
        .attributeModifier(new SettingsTitleModifier())
        .constraintSize({ maxWidth: $$.tag ? '75%' : '100%' })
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
    .width('100%')

    CapsuleSegmentButtonV2({
      items: createTabOptions($$.tips),
      selectedIndex: $$.tabSelectedIndex,
      $selectedIndex: (index: number) => {
        if (index === $$.tabSelectedIndex) {
          return
        }
        $$.onButtonClick(index)
      },
      itemSelectedFontColor: resolveSegmentColor($r('sys.color.white')),
      itemSelectedBackgroundColor: resolveSegmentColor($r('app.color.main_color')),
      backgroundSystemMaterial: new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        colorInvert: true,
        interactive: true,
        lightEffect: {}
      })
    })
      .enabled(($$.itemEnabled ?? true))
  }
  .width('100%')
  .height(100)
  .alignItems(HorizontalAlign.Center)
  .justifyContent(FlexAlign.Center)
  .attributeModifier(new SettingsItemModifier())
  .onClick(() => {
    if (!($$.itemEnabled ?? true)) {
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.vip_feature_only').id))
    }
  })
}

function resolveSegmentColor(resource: Resource): ColorMetrics | undefined {
  try {
    return ColorMetrics.resourceColor(resource)
  } catch (error) {
    salmonLogger.addLog(TAG, 'getColor error', true)
    return undefined
  }
}

function createTabOptions(tips: ResourceStr[]): SegmentButtonV2Items {
  const items = tips.map((tip: ResourceStr): SegmentButtonV2ItemOptions => ({ text: tip }))
  return new SegmentButtonV2Items(items)
}
