import { Binding } from '@kit.ArkUI'
import VideoInfoUtil from '../../utils/VideoInfoUtil'

const SPEED_TEXT_HEIGHT = 36
const SPEED_VERTICAL_PADDING = 4
const SPEED_ITEM_GAP = 2

@Builder
export function PlaybackSpeedListBuilder(selectedSpeed: Binding<number>, onSpeedChange: (speed: number) => void) {
  List({
    space: SPEED_ITEM_GAP,
    initialIndex: Math.max(0, VideoInfoUtil.videoSpeedListAll.indexOf(selectedSpeed.value))
  }) {
    Repeat<number>(VideoInfoUtil.videoSpeedListAll)
      .each((repeatItem: RepeatItem<number>) => {
        ListItem() {
          Row() {
            Text(`${repeatItem.item}x`)
              .fontSize(16)
              .height(SPEED_TEXT_HEIGHT)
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
            top: SPEED_VERTICAL_PADDING,
            bottom: SPEED_VERTICAL_PADDING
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
  // 留出底部滚动空间，让最高倍速在回弹后仍能停在菜单底边上方。
  .contentEndOffset(35)
  .edgeEffect(EdgeEffect.Spring)
  .chainAnimation(true)
  .scrollBar(BarState.Off)
  .width(100)
  .height('75%')
}
