import { Binding, SymbolGlyphModifier } from '@kit.ArkUI'
import type { PlayerControllerInterface } from '../../controller/PlayerControllerFactory'
import { AVPlayerController } from '../../controller/AVPlayerController/AVPlayerController'
import { MpvController } from '../../controller/MpvController/MpvController'
import { MpvDiscTitle } from '../../controller/MpvController/MpvTypes'
import { PlayerEngine } from '../../common/NavigationCommon'

interface PlayerMenuItemsParams {
  player: PlayerControllerInterface
  discTitleMenu: CustomBuilder
  onForward: (time: number) => void
  onScreenMirror: () => void
  onSwitchPlayerEngine: (targetEngine: string) => void
  toggleListenVideo: () => void
}

@Builder
export function DiscTitleMenuBuilder(player: Binding<PlayerControllerInterface>) {
  List() {
    if (player.value instanceof MpvController) {
      Repeat<MpvDiscTitle>(player.value.discTitles)
        .each((entry: RepeatItem<MpvDiscTitle>) => {
          ListItem() {
            Row({ space: 8 }) {
              Column({ space: 4 }) {
                Text($r('app.string.bluray_title_number', entry.item.id + 1))
                  .fontSize(14)
                  .fontWeight(entry.item.selected ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(entry.item.selected ? $r('sys.color.white') : $r('app.color.text_color'))
                Text(entry.item.title)
                  .fontSize(12)
                  .fontColor(entry.item.selected ? $r('sys.color.white') : $r('app.color.text_color'))
                  .opacity(0.7)
                  .maxLines(2)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }
            .padding(12)
            .width('100%')
            .borderRadius(16)
            .backgroundColor(entry.item.selected ? $r('app.color.main_color') : Color.Transparent)
          }.onClick(() => {
            if (player.value instanceof MpvController) {
              player.value.selectDiscTitle(entry.item)
            }
          })
        })
        .key((title: MpvDiscTitle) => title.requestId + ':' + title.id)
        .virtualScroll()
    }
  }.width(300).height('100%').constraintSize({ maxHeight: 320 }).scrollBar(BarState.Auto)
}

@Builder
export function PlayerMenuItemsBuilder($$: PlayerMenuItemsParams) {
  if ($$.player instanceof MpvController && $$.player.discTitles.length > 0) {
    MenuItem({
      content: $r('app.string.bluray_titles'),
      builder: $$.discTitleMenu
    })
  }
  MenuItem({
    content: $r('app.string.forward_80s')
  }).onClick(() => {
    $$.onForward($$.player.playTime + 80 * 1000)
  })
  MenuItem({
    content: $r('app.string.screen_mirror')
  }).onClick(() => {
    $$.onScreenMirror()
  })
  MenuItem({
    content: $$.player.isMpvPlayer() ? $r('app.string.switch_to_system_player') :
      $r('app.string.switch_to_mpv_player')
  }).onClick(() => {
    $$.onSwitchPlayerEngine($$.player.isMpvPlayer() ? PlayerEngine.AV_PLAYER : PlayerEngine.MPV_PLAYER)
  })

  if ($$.player instanceof AVPlayerController || $$.player instanceof MpvController) {
    MenuItem({
      content: $r('app.string.listen_video')
    }).onClick(() => {
      $$.toggleListenVideo()
    })
  }
  MenuItem({
    content: $$.player.superResolutionState ? $r('app.string.disable_super_resolution') :
      $r('app.string.enable_super_resolution'),
  }).onClick(() => {
    $$.player.setSuperResolutionState(!$$.player.superResolutionState)
  })
  if ($$.player instanceof MpvController) {
    MenuItem({
      content: $$.player.debugInfoVisible ? $r('app.string.hide_debug_info') : $r('app.string.show_debug_info'),
    }).onClick(() => {
      if ($$.player instanceof MpvController) {
        $$.player.toggleDebugInfo()
      }
    })
  }
}
