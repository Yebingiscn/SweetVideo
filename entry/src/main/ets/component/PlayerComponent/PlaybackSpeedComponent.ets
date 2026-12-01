import { Binding } from '@kit.ArkUI'
import VideoInfoUtil from '../../utils/VideoInfoUtil'

@Builder
export function PlaybackSpeedListBuilder(selectedSpeed: Binding<number>, onSpeedChange: (speed: number) => void) {
  List({ space: 2, initialIndex: Math.max(0, VideoInfoUtil.videoSpeedListAll.indexOf(selectedSpeed.value)) }) {
    Repeat<number>(VideoInfoUtil.videoSpeedListAll)
      .each((repeatItem: RepeatItem<number>) => {
        ListItem() {
          Row() {
            Text(`${repeatItem.item}x`)
              .fontSize(16)
              .height(36)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.MARQUEE })
              .textAlign(TextAlign.Center)
              .fontColor(repeatItem.item === selectedSpeed.value ? $r('sys.color.white') :
                $r('app.color.text_color'))
          }
          .width('100%')
          .padding({
            left: 8,
            right: 8,
            top: 4,
            bottom: 4
          })
          .backgroundColor(repeatItem.item === selectedSpeed.value ? $r('app.color.main_color') : Color.Transparent)
          .borderRadius(16)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
          .onClick(() => {
            onSpeedChange(repeatItem.item)
          })
        }
      })
      .key((item: number, _index: number) => item.toString()).virtualScroll()
  }
  .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
  .chainAnimation(true)
  .scrollBar(BarState.Off)
  .width(100)
  .height('75%')
}
