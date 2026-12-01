import { LengthMetrics, MutableBinding } from '@kit.ArkUI'
import { DanmakuSession } from '../../utils/DanmakuSession'
import { Setting } from '../../utils/ObservedUtil'
import { ButtonFancyModifier } from '../../common/AttributeModifierConfig'

@Builder
export function DanmakuMenuBuilder(session: MutableBinding<DanmakuSession>, onImport: () => void,
  onOffset: () => void, areaMenu: CustomBuilder, sizeSlider: CustomBuilder, opacitySlider: CustomBuilder) {
  Menu() {
    MenuItem({ content: $r('app.string.show_danmaku') })
      .enabled(session.value.items.length > 0)
      .contentFontColor(session.value.enabled && session.value.items.length > 0 ? $r('sys.color.white') :
        $r('app.color.text_color'))
      .onClick(() => {
        session.value.enabled = !session.value.enabled
      })
      .height(40)
      .backgroundColor(session.value.enabled && session.value.items.length > 0 ? $r('app.color.main_color') :
        Color.Transparent)
      .borderRadius(16)
      .width('100%')
    MenuItem({ content: session.value.loading ? $r('app.string.importing') : $r('app.string.import_local_danmaku') })
      .danmakuItemStyle()
      .enabled(!session.value.loading)
      .onClick(() => onImport())
    if (session.value.items.length > 0) {
      MenuItem({ content: `${session.value.items.length} 条 · ${session.value.name}` })
        .enabled(false)
      MenuItem({
        content: $r('app.string.display_area'),
        builder: areaMenu
      }).danmakuItemStyle()
      MenuItem({ content: $r('app.string.danmaku_time_offset', session.value.offsetMs) })
        .danmakuItemStyle()
        .onClick(() => onOffset())
    }
    MenuItemGroup({
      header: sizeSlider,
      footer: opacitySlider
    })
  }
  .width(270)
  .height('auto')
  .menuItemGroupDivider({ strokeWidth: LengthMetrics.vp(0), color: Color.Transparent })
  .subMenuExpandingMode(SubMenuExpandingMode.STACK_EXPAND)
}

@Builder
export function DanmakuSizeSliderBuilder(session: MutableBinding<DanmakuSession>) {
  Row() {
    Text(`大小 ${Math.round(session.value.fontSize)}号`)
      .fontSize(14)
      .fontColor($r('app.color.text_color'))
      .width(68)
    Slider({
      value: session.value.fontSize,
      min: 14,
      max: 48,
      step: 1,
      style: SliderStyle.InSet
    })
      .onChange((value: number) => {
        session.value.fontSize = value
      })
      .selectedColor($r('app.color.main_color'))
      .enableHapticFeedback(true)
      .layoutWeight(1)
      .trackBorderRadius(16)
      .trackThickness(20)
      .selectedBorderRadius(16)
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      SymbolGlyph($r('sys.symbol.undo'))
        .fontSize(16)
        .fontColor([$r('app.color.text_color')])
    }
    .attributeModifier(new ButtonFancyModifier(28, 28))
    .backgroundColor(Color.Transparent)
    .onClick(() => {
      session.value.fontSize = Math.max(14, Math.min(48, Number(Setting.subtitleSize) || 22))
    })
  }
  .padding({
    left: 8,
    right: 8,
    top: 4,
    bottom: 4
  })
  .width('100%')
}

@Builder
export function DanmakuOpacitySliderBuilder(session: MutableBinding<DanmakuSession>) {
  Row() {
    Text(`透明 ${Math.round(session.value.opacity * 100)}%`)
      .fontSize(14)
      .fontColor($r('app.color.text_color'))
      .width(68)
    Slider({
      value: session.value.opacity * 100,
      min: 10,
      max: 100,
      step: 1,
      style: SliderStyle.InSet
    })
      .onChange((value: number) => {
        session.value.opacity = value / 100
      })
      .selectedColor($r('app.color.main_color'))
      .enableHapticFeedback(true)
      .layoutWeight(1)
      .trackBorderRadius(16)
      .trackThickness(20)
      .selectedBorderRadius(16)
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      SymbolGlyph($r('sys.symbol.undo'))
        .fontSize(16)
        .fontColor([$r('app.color.text_color')])
    }
    .attributeModifier(new ButtonFancyModifier(28, 28))
    .backgroundColor(Color.Transparent)
    .onClick(() => {
      session.value.opacity = 0.8
    })
  }
  .padding({
    left: 8,
    right: 8,
    top: 4,
    bottom: 4
  })
  .width('100%')
}

@Builder
export function DanmakuAreaMenuBuilder(session: MutableBinding<DanmakuSession>) {
  Menu() {
    MenuItem({ content: $r('app.string.area_fullscreen') })
      .danmakuItemStyle()
      .contentFontColor(session.value.area === 1 ? $r('sys.color.white') : $r('app.color.text_color'))
      .backgroundColor(session.value.area === 1 ? $r('app.color.main_color') : Color.Transparent)
      .onClick(() => {
        session.value.area = 1
      })
    MenuItem({ content: $r('app.string.area_top_quarter') })
      .danmakuItemStyle()
      .contentFontColor(session.value.area === 0.25 ? $r('sys.color.white') : $r('app.color.text_color'))
      .backgroundColor(session.value.area === 0.25 ? $r('app.color.main_color') : Color.Transparent)
      .onClick(() => {
        session.value.area = 0.25
      })
    MenuItem({ content: $r('app.string.area_top_half') })
      .danmakuItemStyle()
      .contentFontColor(session.value.area === 0.5 ? $r('sys.color.white') : $r('app.color.text_color'))
      .backgroundColor(session.value.area === 0.5 ? $r('app.color.main_color') : Color.Transparent)
      .onClick(() => {
        session.value.area = 0.5
      })
    MenuItem({ content: $r('app.string.area_top_three_quarter') })
      .danmakuItemStyle()
      .contentFontColor(session.value.area === 0.75 ? $r('sys.color.white') : $r('app.color.text_color'))
      .backgroundColor(session.value.area === 0.75 ? $r('app.color.main_color') : Color.Transparent)
      .onClick(() => {
        session.value.area = 0.75
      })
  }
}

@Extend(MenuItem)
function danmakuItemStyle() {
  .height(40)
  .borderRadius(16)
  .width('100%')
  .contentFontColor($r('app.color.text_color'))
}
