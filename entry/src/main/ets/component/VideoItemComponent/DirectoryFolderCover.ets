import { Binding } from '@kit.ArkUI'
import { ImageFancyModifier } from '../../common/AttributeModifierConfig'
import { PathUtils } from '../../utils/PathUtils'

@Builder
export function DirectoryFolderCoverImages(dates: Binding<string[]>) {
  Image($r('app.media.sweet_video_alt'))
    .attributeModifier(new ImageFancyModifier(12, '100%', '100%'))
  if (dates.value.length === 1) {
    Image(PathUtils.coverUri(dates.value[0]))
      .dynamicRangeMode(DynamicRangeMode.CONSTRAINT)
      .attributeModifier(new ImageFancyModifier(12, '100%', '100%'))
  } else if (dates.value.length > 1) {
    // 按实际封面数量排布：两张左右分栏，三张左大右小，四张四格。
    Repeat<string>(dates.value)
      .each((cover: RepeatItem<string>) => {
        Image(PathUtils.coverUri(cover.item))
          .dynamicRangeMode(DynamicRangeMode.CONSTRAINT)
          .draggable(false)
          .autoResize(true)
          .width('50%')
          .height(dates.value.length === 2 ||
            (dates.value.length === 3 && cover.index === 0) ? '100%' : '50%')
          .objectFit(ImageFit.Cover)
          .position({
            x: `${dates.value.length === 3 ? (cover.index === 0 ? 0 : 50) :
              (cover.index % 2) * 50}%`,
            y: `${dates.value.length === 2 || cover.index === 0 ? 0 :
              (dates.value.length === 3 ? cover.index - 1 :
                Math.floor(cover.index / 2)) * 50}%`
          })
      })
      .key((date: string) => date)
  }
}

@Builder
export function DirectoryFolderBadge() {
  SymbolGlyph($r('sys.symbol.folder'))
    .fontSize(14)
    .fontColor([$r('app.color.main_color')])
    .padding(5)
    .backgroundColor($r('app.color.start_window_background'))
    .borderRadius(10)
    .margin(6)
}
