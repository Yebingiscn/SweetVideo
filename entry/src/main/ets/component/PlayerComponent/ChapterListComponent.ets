import { Binding } from '@kit.ArkUI'
import { MpvChapter } from '../../controller/MpvController/MpvTypes'
import TimeUtil from '../../utils/TimeUtil'

@Builder
export function ChapterListBuilder(chapters: Binding<MpvChapter[]>, onSelect: (index: number) => void) {
  Column() {
    if (chapters.value.length > 0) {
      Repeat<MpvChapter>(chapters.value)
        .each((repeatItem: RepeatItem<MpvChapter>) => {
          Row() {
            Text(repeatItem.item.title)
              .fontSize(14)
              .fontColor($r('app.color.text_color'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)

            Text(TimeUtil.convertSSToHHMMSS(repeatItem.item.time))
              .fontSize(12)
              .fontColor($r('app.color.text_color'))
              .opacity(0.8)
              .margin({ left: 8 })
          }
          .width('100%')
          .height(40)
          .padding({ left: 12, right: 12 })
          .borderRadius(12)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
          .onClick(() => {
            onSelect(repeatItem.item.index)
          })
        })
        .key((item: MpvChapter) => item.index.toString() + item.title)
    } else {
      Text($r('app.string.no_chapters'))
        .fontSize(14)
        .fontColor($r('app.color.text_color'))
        .opacity(0.5)
        .padding(12)
    }
  }
  .width(235)
}
