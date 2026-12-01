import { SafeHeight } from '../../utils/ObservedUtil'

const VIDEO_ALPHABET_INDEXER_WIDTH: number = 28
const INDEXER_OUTER_MARGIN: number = 6

export function getVideoListPaddingForIndexer(visible: boolean, alignLeft: boolean): Padding {
  const adjacentPadding = visible ? 4 : 16
  return {
    left: alignLeft ? adjacentPadding : 16,
    right: alignLeft ? 16 : adjacentPadding
  }
}

export interface VideoAlphabetIndexerParams {
  letters: string[]
  selected: number
  onSelect: (index: number) => void
  alignLeft: boolean
  topInset?: number
}

@Builder
export function VideoAlphabetIndexerBuilder($$: VideoAlphabetIndexerParams) {
  AlphabetIndexer({ arrayValue: $$.letters, selected: $$.selected })
    .onSelect((index: number) => {
      $$.onSelect(index)
    })
    .color($r('app.color.text_color'))
    .selectedColor($r('sys.color.white'))
    .popupColor($r('app.color.main_color'))
    .selectedBackgroundColor($r('app.color.main_color'))
    .popupBackground($r('app.color.start_window_background'))
    .itemSize(16)
    .width(VIDEO_ALPHABET_INDEXER_WIDTH)
    .autoCollapse(true)
    .height(`calc(100% - ${($$.topInset ?? 0) + SafeHeight.bottomSafeHeight}vp)`)
    .margin({
      top: $$.topInset ?? 0,
      bottom: SafeHeight.bottomSafeHeight,
      left: $$.alignLeft ? INDEXER_OUTER_MARGIN : 0,
      right: $$.alignLeft ? 0 : INDEXER_OUTER_MARGIN
    })
}
