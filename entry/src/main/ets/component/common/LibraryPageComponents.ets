import { DirectoryBarItem, DirectoryBreadcrumb } from './DirectoryBar'
import { LengthMetrics } from '@kit.ArkUI'
import {
  hdsMaterial, HdsNavigationMenuItemOptions, HdsNavigationTitleBarOptions, HdsTitleBarContentStyle, ScrollEffectType,
  TitleBarContentOptions
} from '@kit.UIDesignKit'
import { SafeHeight, Setting } from '../../utils/ObservedUtil'

export const LIBRARY_PAGE_GUTTER: number = 16
export const LIBRARY_DIRECTORY_ACTION_HEIGHT: number = 40
export const LIBRARY_LIST_GAP: number = 10
export const LIBRARY_CARD_RADIUS: number = 12

export function libraryCardBackground(grid: boolean = false): ResourceColor | undefined {
  if (Setting.listItemBackgroundBlur) {
    return undefined
  }
  return grid && Setting.backgroundImageSrc.length > 0 ?
    $r('app.color.start_window_background_blur') : $r('app.color.list_item_background')
}

export function libraryTitleBar(content: TitleBarContentOptions): HdsNavigationTitleBarOptions {
  const contentStyle: HdsTitleBarContentStyle = {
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
  return {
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
        backgroundStyle: { backgroundColor: $r('sys.color.ohos_id_color_background') },
        contentStyle: contentStyle
      },
      scrollEffectStyle: {
        backgroundStyle: { backgroundColor: $r('sys.color.ohos_id_color_background_transparent') },
        contentStyle: contentStyle
      }
    },
    content: content
  }
}

export function networkLibraryTitleBar(title: string, loading: boolean, onAdd: () => void,
  onRefresh?: () => void): HdsNavigationTitleBarOptions {
  const items: HdsNavigationMenuItemOptions[] = []
  if (onRefresh !== undefined) {
    items.push({
      content: {
        label: $r('app.string.refresh'),
        icon: $r('sys.symbol.arrow_clockwise'),
        isEnabled: !loading,
        action: onRefresh
      }
    })
  }
  items.push({
    content: {
      label: $r('app.string.add_server'),
      icon: $r('sys.symbol.plus'),
      isEnabled: !loading,
      action: onAdd
    }
  })
  return libraryTitleBar({ title: { mainTitle: title }, menu: { value: items } })
}

interface LibraryEmptyStateOptions {
  icon?: Resource
  title: ResourceStr
  description?: ResourceStr
}

@Builder
export function LibraryEmptyState($$: LibraryEmptyStateOptions) {
  Column({ space: 10 }) {
    if ($$.icon !== undefined) {
      Stack() {
        SymbolGlyph($$.icon)
          .fontSize(26)
          .fontColor([$r('sys.color.font_secondary')])
      }
      .width(56)
      .height(56)
      .borderRadius(28)
      .backgroundColor($r('app.color.list_item_background'))
      .margin({ bottom: 6 })
    }

    Text($$.title)
      .width('100%')
      .fontSize(18)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_color'))
      .textAlign(TextAlign.Center)
    if ($$.description !== undefined) {
      Text($$.description)
        .width('100%')
        .fontSize(14)
        .fontColor($r('sys.color.font_secondary'))
        .textAlign(TextAlign.Center)
    }
  }
  .width('100%')
  .layoutWeight(1)
  .alignItems(HorizontalAlign.Center)
  .justifyContent(FlexAlign.Center)
  .padding({ left: 24, right: 24, top: 24, bottom: 24 + SafeHeight.bottomSafeHeight })
}

@Builder
export function LibraryLoadingState() {
  Column() {
    LoadingProgress().width(32).height(32).color($r('app.color.main_color'))
  }
  .width('100%')
  .layoutWeight(1)
  .justifyContent(FlexAlign.Center)
  .padding({ bottom: SafeHeight.bottomSafeHeight })
}

interface NetworkDirectoryBarOptions {
  connection: string
  rootTitle: ResourceStr
  path: string
  loading: boolean
  scroller: Scroller
  onOpenConnections: () => void
  onOpenFolder: (path: string) => void
  onPlayDisc?: () => void
}

const NETWORK_CONNECTIONS_ID: string = '/'

function networkDirectoryItems(connection: string, rootTitle: ResourceStr, path: string): DirectoryBarItem[] {
  const items: DirectoryBarItem[] = [{ id: NETWORK_CONNECTIONS_ID, title: connection }, { id: '', title: rootTitle }]
  if (path) {
    const parts = path.split('/')
    parts.forEach((name: string, index: number) => {
      items.push({ id: parts.slice(0, index + 1).join('/'), title: name })
    })
  }
  return items
}

@Builder
export function NetworkDirectoryBar($$: NetworkDirectoryBarOptions) {
  Column({ space: 8 }) {
    DirectoryBreadcrumb({
      scroller: $$.scroller,
      items: networkDirectoryItems($$.connection, $$.rootTitle, $$.path),
      currentId: $$.path,
      enabled: !$$.loading,
      onSelect: (id: string) => {
        if (id === NETWORK_CONNECTIONS_ID) {
          $$.onOpenConnections()
        } else if (id !== $$.path) {
          $$.onOpenFolder(id)
        }
      }
    })
    if ($$.onPlayDisc !== undefined) {
      Button($r('app.string.play_bluray'))
        .fontSize(14)
        .height(LIBRARY_DIRECTORY_ACTION_HEIGHT)
        .width('100%')
        .backgroundColor($r('app.color.main_color'))
        .enabled(!$$.loading)
        .onClick(() => $$.onPlayDisc?.())
    }
  }
  .width('100%')
  .padding({ left: LIBRARY_PAGE_GUTTER, right: LIBRARY_PAGE_GUTTER, top: 6, bottom: 2 })
}

interface NetworkItemTextOptions {
  title: string
  detail: ResourceStr
  maxLines: number
}

@Builder
export function NetworkItemText($$: NetworkItemTextOptions) {
  Column({ space: 4 }) {
    Text($$.title)
      .fontSize(16)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_color'))
      .maxLines($$.maxLines)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
    Text($$.detail)
      .fontSize(13)
      .fontColor($r('sys.color.font_secondary'))
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
  }
  .width('100%')
  .alignItems(HorizontalAlign.Start)
}

interface NetworkServerRowOptions {
  name: string
  address: string
  onEdit: () => void
}

@Builder
export function NetworkServerRow($$: NetworkServerRowOptions) {
  Row({ space: 12 }) {
    SymbolGlyph($r('sys.symbol.folder'))
      .fontSize(26)
      .fontColor([$r('sys.color.icon_primary')])
    Column() {
      NetworkItemText({ title: $$.name, detail: $$.address, maxLines: 1 })
    }.layoutWeight(1)
    Button($r('app.string.edit'))
      .height(LIBRARY_DIRECTORY_ACTION_HEIGHT)
      .fontSize(13)
      .fontColor($r('app.color.text_color'))
      .backgroundColor($r('sys.color.comp_background_tertiary'))
      .flexShrink(0)
      .onClick(() => $$.onEdit())
  }
  .width('100%')
  .padding(12)
  .borderRadius(LIBRARY_CARD_RADIUS)
  .backgroundColor(libraryCardBackground())
  .backdropBlur(Setting.listItemBackgroundBlur ? 150 : 0)
}
