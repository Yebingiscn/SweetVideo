import { Binding } from '@kit.ArkUI'
import type { PlayerControllerInterface } from '../../controller/PlayerControllerFactory'
import { VideoTrack } from '../../controller/PlayerVideoTracks'
import ToolsUtil from '../../utils/ToolsUtil'
import { salmonLogger } from 'salmonlogger'

function getVideoTrackLabel(track: VideoTrack): string {
  const details: string[] = []
  if (track.title) {
    details.push(track.title)
  }
  if (track.width > 0 && track.height > 0) {
    details.push(`${track.width}×${track.height}`)
  }
  if (track.fps > 0) {
    details.push(`${Math.round(track.fps * 100) / 100} fps`)
  }
  if (track.codec) {
    details.push(track.codec)
  }
  return `${track.id} : ${details.join(' · ') || ToolsUtil.getStringResource($r('app.string.video_track').id)}`
}

@Builder
export function VideoTrackBuilder(player: Binding<PlayerControllerInterface>) {
  Column({ space: 4 }) {
    Text($r('app.string.video_track')).fontSize(18).fontColor($r('app.color.text_color'))
    Scroll() {
      Column() {
        Repeat<VideoTrack>(player.value.videoTracks.tracks)
          .each((item: RepeatItem<VideoTrack>) => {
            Text(`${item.item.selected ? '✓ ' : ''}${getVideoTrackLabel(item.item)}`)
              .fontSize(16)
              .fontColor(item.item.selected ? Color.White : $r('app.color.text_color'))
              .padding(12)
              .width('100%')
              .borderRadius(16)
              .backgroundColor(item.item.selected ? $r('app.color.main_color') : Color.Transparent)
              .enabled(!player.value.videoTracks.switching)
              .onClick(() => {
                const currentPlayer = player.value
                currentPlayer.videoTracks.select(item.item.id).catch(() => {
                  salmonLogger.addLog('VideoTrack', '视频轨道切换未成功，保留引擎实际选择', true)
                  ToolsUtil.showToast(ToolsUtil.getStringResource(currentPlayer.isMpvPlayer() ?
                    $r('app.string.video_track_switch_failed').id : $r('app.string.video_track_system_failed').id))
                })
              })
          })
          .key((track: VideoTrack) => `${track.id}`)
      }.width('100%')
    }.constraintSize({ maxHeight: 320 }).width('100%')

    if (player.value.videoTracks.switching) {
      Text($r('app.string.video_track_switching')).fontSize(14).fontColor($r('app.color.text_color'))
    }
  }.width(300).padding(8)
}
