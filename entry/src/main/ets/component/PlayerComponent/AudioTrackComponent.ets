import { Binding, UIUtils } from '@kit.ArkUI'
import { AudioTrack } from '../../interfaces/AudioTrackInterface'
import { MpvAudioTrack } from '../../controller/MpvController/MpvTypes'
import type { PlayerControllerInterface } from '../../controller/PlayerControllerFactory'
import { MpvController } from '../../controller/MpvController/MpvController'
import { ButtonFancyModifier } from '../../common/AttributeModifierConfig'
import VideoOperateUtil from '../../utils/VideoOperateUtil'
import VideoInfoUtil from '../../utils/VideoInfoUtil'
import { AudioChannelBuilder } from './AudioChannelComponent'
import { AUDIO_TYPE } from '../../common/enum/HDR_TYPE'
import ToolsUtil from '../../utils/ToolsUtil'
import { userData } from '../common/UserLoginComponent'
import { GradientTagBuilder, SolidColorTagBuilder } from '../common/MediaTagBuilder'

// 定义联合类型
type TrackType = AudioTrack | MpvAudioTrack

const CHANNEL_MAP: Record<number, string> = {
  1: 'Mono',
  2: '2.0',
  3: '2.1',
  4: '3.1',
  5: '4.0',
  6: '5.1',
  7: '6.1',
  8: '7.1',
  10: '5.1.4',
  12: '7.1.4'
}

function isCurrentTrackStereo(player: PlayerControllerInterface): boolean {
  if (player instanceof MpvController) {
    const selectedIdx = player.audioTrackSelected
    const audioTracks = player.audioTrack
    if (selectedIdx >= 0 && selectedIdx < audioTracks.length) {
      return audioTracks[selectedIdx].channels === 2
    }
  }
  return false
}

// 检查是否是 AudioTrack
function isAudioTrack(item: TrackType): boolean {
  const track = item as AudioTrack
  return track.index != undefined && track.language != undefined
}

// 检查是否是 MpvAudioTrack
function isMpvAudioTrack(item: TrackType): boolean {
  const track = item as MpvAudioTrack
  return track.id != undefined && track.lang != undefined
}

// 获取轨道索引
function getTrackIndex(item: TrackType): number {
  if (isAudioTrack(item)) {
    return (item as AudioTrack).index
  } else if (isMpvAudioTrack(item)) {
    return (item as MpvAudioTrack).id
  }
  return 0
}

function getFormattedTrackName(item: TrackType): string {
  const langName = getLanguageName(item)
  if (isMpvAudioTrack(item)) {
    const track = item as MpvAudioTrack
    const parts: string[] = []
    if (track.external) {
      parts.push(ToolsUtil.getStringResource($r('app.string.audio_external_label').id))
    }
    if (track.title) {
      parts.push(track.title)
    }
    if (track.channels) {
      parts.push(CHANNEL_MAP[track.channels] ?? `${track.channels}ch`)
    }
    if (langName) {
      parts.push(langName)
    }
    return parts.length > 0 ? parts.join(' · ') : `Track ${track.id}`
  }
  if (isAudioTrack(item)) {
    const track = item as AudioTrack
    const parts: string[] = []
    if (track.name) {
      parts.push(track.name)
    }
    if (track.channelCount) {
      parts.push(CHANNEL_MAP[track.channelCount] ?? `${track.channelCount}ch`)
    }
    if (langName) {
      parts.push(langName)
    }
    return parts.length > 0 ? parts.join(' · ') : `Track ${track.index}`
  }
  return ''
}

// 获取轨道语言
function getTrackLanguage(item: TrackType): string {
  if (isAudioTrack(item)) {
    return (item as AudioTrack).language
  } else if (isMpvAudioTrack(item)) {
    return (item as MpvAudioTrack).lang
  }
  return ''
}

// 获取轨道语言名称
function getLanguageName(item: TrackType): string {
  const language = getTrackLanguage(item)
  return VideoOperateUtil.getLanguageName(language)
}

function getTrackAudioType(item: TrackType): number {
  if (isAudioTrack(item)) {
    const track = item as AudioTrack
    const codec = (track?.mime?.split('/')[1] ?? '').toLowerCase()
    if (codec === 'av3a') {
      return AUDIO_TYPE.AUDIO_VIVID
    }
    if (isDolbyAudioCodec(codec)) {
      return AUDIO_TYPE.DOLBY_AUDIO
    }
    if (codec === 'dts' || codec === 'dca') {
      return AUDIO_TYPE.DTS
    }
  }
  if (isMpvAudioTrack(item)) {
    const track = item as MpvAudioTrack
    const codec = (track?.codec ?? '').toLowerCase()
    if (codec === 'av3a') {
      return AUDIO_TYPE.AUDIO_VIVID
    }
    if (isDolbyAudioCodec(codec)) {
      return AUDIO_TYPE.DOLBY_AUDIO
    }
    if (codec.includes('dts') || codec.includes('dca')) {
      return AUDIO_TYPE.DTS
    }
  }
  return AUDIO_TYPE.NONE
}

// 获取唯一键
function getKey(item: TrackType): string {
  if (isAudioTrack(item)) {
    const track = item as AudioTrack
    return track.name + track.index
  } else if (isMpvAudioTrack(item)) {
    const track = item as MpvAudioTrack
    return track.title + track.id
  }
  return ''
}

function isDolbyAudioCodec(codec: string): boolean {
  return codec.includes('truehd') || codec.includes('mlp') ||
    codec.includes('eac3') || codec.includes('e-ac-3') || codec.includes('ec-3') ||
    codec === 'ac3' || codec.includes('ac3_') || codec.includes('ac-3')
}

@Builder
export function AudioTrackBuilder(player: Binding<PlayerControllerInterface>, audioEffectActive: Binding<boolean>,
  onSelect: (index: number) => void, onOffset: () => void, onAudioEffects: () => void) {
  Column() {
    Repeat<TrackType>(player.value.audioTrack)
      .each((repeatItem: RepeatItem<TrackType>) => {
        Row() {
          Text(`${getTrackIndex(repeatItem.item)} : ${getFormattedTrackName(repeatItem.item)}`)
            .fontSize(18)
            .height(40)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.MARQUEE })
            .fontColor(player.value.audioTrackSelected === repeatItem.index ? $r('sys.color.white') :
              $r('app.color.text_color'))

          if (getTrackAudioType(repeatItem.item) === AUDIO_TYPE.AUDIO_VIVID) {
            GradientTagBuilder({
              symbol: $r('sys.symbol.hdr'),
              label: 'AUDIO Vivid',
              height: 22,
              paddingH: 5,
              marginLeft: 0,
              marginRight: 0,
              marginBottom: 0
            })
          } else if (getTrackAudioType(repeatItem.item) === AUDIO_TYPE.DOLBY_AUDIO) {
            SolidColorTagBuilder({
              symbol: $r('sys.symbol.dolby_fill'),
              label: 'DOLBY AUDIO',
              symbolSize: 16,
              height: 22,
              paddingH: 5,
              marginLeft: 0,
              marginRight: 0,
              marginBottom: 0
            })
          } else if (getTrackAudioType(repeatItem.item) === AUDIO_TYPE.DTS) {
            SolidColorTagBuilder({
              symbol: $r('sys.symbol.dts_circle'),
              label: 'DTS',
              bgColor: '#dd403d',
              height: 22,
              paddingH: 5,
              marginLeft: 0,
              marginRight: 0,
              marginBottom: 0
            })
          }
        }
        .padding({
          left: 8,
          right: 8,
          top: 4,
          bottom: 4
        })
        .width('100%')
        .backgroundColor(
          player.value.audioTrackSelected === repeatItem.index ? $r('app.color.main_color') : Color.Transparent)
        .borderRadius(16)
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
        .onClick(() => {
          onSelect(repeatItem.index ?? 0)
        })
      })
      .key((item: TrackType, _index: number) => getKey(item))
    if (player.value instanceof MpvController && player.value.usbExclusiveActive) {
      Text(player.value.usbVolumeStatus).fontSize(12).fontColor($r('app.color.text_color'))
      Row() {
        Text('USB').fontSize(16).fontColor($r('app.color.text_color')).width(35)
        Slider({
          value: player.value.usbVolume,
          min: 0,
          max: 100,
          step: 1,
          style: SliderStyle.InSet
        })
          .onChange((value) => {
            if (player.value instanceof MpvController) {
              player.value.audioController.setUsbVolume(value)
            }
          })
          .selectedColor($r('app.color.main_color'))
          .enableHapticFeedback(true)
          .layoutWeight(1)
          .trackBorderRadius(16)
          .trackThickness(20)
          .selectedBorderRadius(16)
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.undo')).fontSize(16).fontColor([$r('app.color.text_color')])
        }
        .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
        .attributeModifier(new ButtonFancyModifier(28, 28))
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          if (player.value instanceof MpvController) {
            player.value.audioController.setUsbVolume(50)
          }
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
    if (isCurrentTrackStereo(player.value)) {
      AudioChannelBuilder(UIUtils.makeBinding<number>(() => player.value.audioChannelMode), (mode: number) => {
        if (player.value instanceof MpvController) {
          player.value.audioController.setAudioChannelMode(mode)
        }
      })
    }

    Row() {
      Text($r('app.string.loudness'))
        .fontSize(16)
        .fontColor($r('app.color.text_color'))
        .width(35)
      Slider({
        value: player.value.volumeLoudnessGain,
        min: -90,
        max: 24,
        step: 1,
        style: SliderStyle.InSet
      })
        .onChange((value) => {
          player.value.audioController.setLoudnessGain(value)
        })
        .selectedColor($r('app.color.main_color'))
        .enableHapticFeedback(true)
        .layoutWeight(1)
        .trackBorderRadius(16)
        .selectedColor($r('app.color.main_color'))
        .enableHapticFeedback(true)
        .trackThickness(20)
        .selectedBorderRadius(16)
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        SymbolGlyph($r('sys.symbol.undo'))
          .fontSize(16)
          .fontColor([$r('app.color.text_color')])
      }
      .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
      .attributeModifier(new ButtonFancyModifier(28, 28))
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        player.value.audioController.setLoudnessGain(0)
      })
    }
    .padding({
      left: 8,
      right: 8,
      top: 4,
      bottom: 4
    })
    .width('100%')

    Row() {
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.rays'))
            .fontSize(18)
            .fontColor([audioEffectActive.value ? $r('sys.color.white') : $r('app.color.text_color')])
          Text($r('app.string.sweet_audio_effect'))
            .fontSize(16)
            .fontColor(audioEffectActive.value ? $r('sys.color.white') : $r('app.color.text_color'))
          Text('VIP')
            .fontSize(12)
            .fontColor(audioEffectActive.value ? $r('app.color.main_color') : $r('sys.color.white'))
            .backgroundColor(audioEffectActive.value ? $r('sys.color.white') : $r('app.color.main_color'))
            .borderRadius(6)
            .padding({
              left: 4,
              right: 4,
              top: 1,
              bottom: 1
            })
        }
        .width('100%')
      }
      .attributeModifier(new ButtonFancyModifier('100%', 40))
      .padding({ left: 20, right: 10 })
      .enabled(userData.isVip)
      .onClick(() => onAudioEffects())
      .backgroundColor(audioEffectActive.value ? $r('app.color.main_color') : Color.Transparent)
    }
    .width('100%')
    .onClick(() => {
      if (!userData.isVip) {
        ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.vip_feature_only').id))
      }
    })

    if (player.value.audioTrack.length > 0 && VideoInfoUtil.hasVideoTrack(player.value.nowPlaying)) {
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Text($r('app.string.audio_track_offset'))
          .fontSize(16)
          .fontColor($r('app.color.text_color'))
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      .attributeModifier(new ButtonFancyModifier('100%', 40))
      .padding({ left: 20, right: 10 })
      .backgroundColor(Color.Transparent)
      .onClick(() => onOffset())
    }

    if (player.value instanceof MpvController) {
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Text(player.value.externalAudioImporting ? $r('app.string.audio_external_importing') :
          (player.value.nowPlaying?.external_audio_file ? $r('app.string.audio_external_replace') :
            $r('app.string.audio_external_import')))
          .fontSize(16)
          .fontColor($r('app.color.text_color'))
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      .attributeModifier(new ButtonFancyModifier('100%', 40))
      .padding({ left: 20, right: 10 })
      .backgroundColor(Color.Transparent)
      .enabled(!player.value.externalAudioImporting)
      .onClick(() => {
        if (player.value instanceof MpvController) {
          player.value.audioController.importExternalAudio()
        }
      })

    }
  }
  .width(270)
  .justifyContent(FlexAlign.Center)
  .alignItems(HorizontalAlign.Center)
}
