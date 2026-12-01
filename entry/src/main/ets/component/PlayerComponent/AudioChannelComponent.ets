import { Binding } from '@kit.ArkUI'
import { MpvAudioChannelMode } from '../../controller/MpvController/MpvTypes'

class ChannelOption {
  mode: number = 0
  label: ResourceStr = ''

  constructor(mode: number, label: ResourceStr) {
    this.mode = mode
    this.label = label
  }
}

const CHANNEL_OPTIONS: ChannelOption[] = [
  new ChannelOption(MpvAudioChannelMode.STEREO, $r('app.string.channel_stereo')),
  new ChannelOption(MpvAudioChannelMode.LEFT_ONLY, $r('app.string.channel_left_only')),
  new ChannelOption(MpvAudioChannelMode.RIGHT_ONLY, $r('app.string.channel_right_only'))
]

@Builder
export function AudioChannelBuilder(selectedMode: Binding<number>, onSelect: (mode: number) => void) {
  Row() {
    Repeat<ChannelOption>(CHANNEL_OPTIONS)
      .each((repeatItem: RepeatItem<ChannelOption>) => {
        Text(repeatItem.item.label)
          .fontSize(14)
          .height(32)
          .padding({ left: 8, right: 8 })
          .maxLines(1)
          .fontColor(selectedMode.value === repeatItem.item.mode ? $r('sys.color.white') :
            $r('app.color.text_color'))
          .backgroundColor(
            selectedMode.value === repeatItem.item.mode ? $r('app.color.main_color') : Color.Transparent)
          .borderRadius(16)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
          .onClick(() => {
            onSelect(repeatItem.item.mode)
          })
      })
      .key((item: ChannelOption) => item.mode.toString())
  }
  .padding({ top: 8 })
  .width('100%')
  .justifyContent(FlexAlign.SpaceEvenly)
  .alignItems(VerticalAlign.Center)
}
