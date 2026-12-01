import { MenuFancyModifier } from '../../common/AttributeModifierConfig'
import { SortField } from '../../common/enum/SortField'
import ToolsUtil from '../../utils/ToolsUtil'

interface SortMenuItem {
  field: SortField
  textResource: Resource
  defaultAsc: boolean
}

export const VIDEO_SORT_MENU_ITEMS: SortMenuItem[] = [
  { field: SortField.RECENT_PLAY, textResource: $r('app.string.sort_by_recent_play'), defaultAsc: false },
  { field: SortField.DATETIME, textResource: $r('app.string.sort_by_datetime'), defaultAsc: false },
  { field: SortField.TIME, textResource: $r('app.string.sort_by_time'), defaultAsc: false },
  { field: SortField.NAME, textResource: $r('app.string.sort_by_name'), defaultAsc: true }
]

export const FOLDER_SORT_MENU_ITEMS: SortMenuItem[] = [
  { field: SortField.FOLDER_NAME, textResource: $r('app.string.sort_folder_by_name'), defaultAsc: true },
  { field: SortField.FOLDER_DATETIME, textResource: $r('app.string.sort_folder_by_datetime'), defaultAsc: false },
  { field: SortField.FOLDER_COUNT, textResource: $r('app.string.sort_folder_by_count'), defaultAsc: false }
]

interface SortMenuParams {
  currentSortField: SortField | ''
  currentSortAsc: boolean
  pinyinSort: boolean
  pinyinSortField: SortField
  items: SortMenuItem[]
  onSort: (field: SortField, defaultAsc: boolean) => void
  onPinyinSortChange: (value: boolean) => void
}

@Builder
export function SortMenuBuilder($$: SortMenuParams) {
  Menu() {
    Repeat<SortMenuItem>($$.items).each((ri: RepeatItem<SortMenuItem>) => {
      MenuItem({
        content: ToolsUtil.getStringResource(ri.item.textResource.id) + getSortIndicator(ri.item.field, $$.currentSortField, $$.currentSortAsc)
      })
        .contentFontColor($$.currentSortField === ri.item.field ? $r('sys.color.white') :
          $r('app.color.text_color'))
        .backgroundColor($$.currentSortField === ri.item.field ? $r('app.color.main_color') : Color.Transparent)
        .height(40)
        .margin({ top: 2, bottom: 2 })
        .borderRadius(16)
        .onClick(() => {
          $$.onSort(ri.item.field, ri.item.defaultAsc)
        })
    }).key((item: SortMenuItem) => item.field)
    if ($$.currentSortField === $$.pinyinSortField) {
      MenuItem({
        content: $r('app.string.pinyin_sort')
      })
        .contentFontColor($$.pinyinSort ? $r('sys.color.white') : $r('app.color.text_color'))
        .backgroundColor($$.pinyinSort ? $r('app.color.main_color') : Color.Transparent)
        .height(40)
        .margin({ top: 2, bottom: 2 })
        .borderRadius(16)
        .onClick(() => {
          $$.onPinyinSortChange(!$$.pinyinSort)
        })
    }
  }.attributeModifier(new MenuFancyModifier())
}

function getSortIndicator(field: SortField, currentSortField: SortField | '', currentSortAsc: boolean): string {
  return currentSortField === field ? (currentSortAsc ? ' ↑' : ' ↓') : ''
}
