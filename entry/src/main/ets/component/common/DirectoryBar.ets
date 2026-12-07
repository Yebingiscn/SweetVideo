import { uiMaterial } from '@kit.ArkUI'
import { LightMaterialModifier } from '../../common/AttributeModifierConfig'
import { MaterialCapability } from '../../common/MaterialCapability'
import { KeyboardShortcuts } from '../../utils/KeyboardShortcuts'

export const DIRECTORY_TAB_HEIGHT: number = 32
export const DIRECTORY_BAR_HEIGHT: number = 36

export interface DirectoryBarItem {
  id: string
  title: ResourceStr
  count?: number
  menu?: CustomBuilderT<ResponseType>
}

interface DirectoryTabOptions {
  item: DirectoryBarItem
  current: boolean
  enabled: boolean
  onSelect: () => void
  onKeyboardActivate?: () => void
}

@Builder
export function DirectoryFolderTab($$: DirectoryTabOptions) {
  Button({ type: ButtonType.Normal, stateEffect: true }) {
    Text() {
      Span($$.item.title)
      if ($$.current && $$.item.count !== undefined) {
        Span(` (${$$.item.count})`)
      }
    }
    .fontSize(13)
    .fontWeight($$.current ? FontWeight.Bold : FontWeight.Medium)
    .fontColor($$.current ? $r('sys.color.white') : $r('app.color.text_color'))
    .maxLines(1)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
  }
  .attributeModifier(new LightMaterialModifier())
  .height(DIRECTORY_TAB_HEIGHT)
  .constraintSize({ minWidth: 64, maxWidth: 240 })
  .padding({ left: 16, right: 16 })
  .borderRadius(16)
  .backgroundColor($$.current ? $r('app.color.main_color') : Color.Transparent)
  .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
  .enabled($$.enabled)
  .onClick(() => $$.onSelect())
  .onKeyEvent((event: KeyEvent): boolean => {
    if ($$.onKeyboardActivate && KeyboardShortcuts.activate(event)) {
      $$.onKeyboardActivate()
    }
    return false
  })
  .bindContextMenuWithResponse($$.item.menu, {
    systemMaterial: $$.item.menu !== undefined && MaterialCapability.hdsSupported ?
      new uiMaterial.ImmersiveMaterial({ style: uiMaterial.ImmersiveStyle.ULTRA_THICK }) : undefined
  })
}

interface DirectoryBreadcrumbOptions {
  scroller: Scroller
  items: DirectoryBarItem[]
  currentId: string
  enabled: boolean
  onSelect: (id: string) => void
  onKeyboardActivate?: () => void
}

@Builder
export function DirectoryBreadcrumb($$: DirectoryBreadcrumbOptions) {
  Scroll($$.scroller) {
    Row({ space: 8 }) {
      Repeat<DirectoryBarItem>($$.items)
        .each((entry: RepeatItem<DirectoryBarItem>) => {
          Row({ space: 8 }) {
            if (entry.index > 0) {
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(10)
                .fontColor([$r('sys.color.font_tertiary')])
            }
            DirectoryFolderTab({
              item: entry.item,
              current: $$.currentId === entry.item.id,
              enabled: $$.enabled,
              onSelect: () => $$.onSelect(entry.item.id),
              onKeyboardActivate: $$.onKeyboardActivate
            })
          }
        })
        .key((item: DirectoryBarItem) => item.id)
    }
    .height(DIRECTORY_BAR_HEIGHT)
    .justifyContent(FlexAlign.Start)
    .onSizeChange(() => $$.scroller.scrollEdge(Edge.End))
  }
  .width('100%')
  .height(DIRECTORY_BAR_HEIGHT)
  .scrollable(ScrollDirection.Horizontal)
  .scrollBar(BarState.Off)
  .align(Alignment.Start)
}
