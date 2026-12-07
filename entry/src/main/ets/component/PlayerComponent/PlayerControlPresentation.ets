import { PlayerControlId } from '../../utils/PlayerControlsLayout'

export function playerControlLabel(id: PlayerControlId): Resource {
  switch (id) {
    case PlayerControlId.PICTURE_IN_PICTURE:
      return $r('app.string.player_control_pip')
    case PlayerControlId.DANMAKU:
      return $r('app.string.local_danmaku')
    case PlayerControlId.SUBTITLES:
      return $r('app.string.player_control_subtitles')
    case PlayerControlId.VIDEO_TRACK:
      return $r('app.string.video_track')
    case PlayerControlId.AUDIO_TRACK:
      return $r('app.string.player_control_audio_track')
    case PlayerControlId.CHAPTERS:
      return $r('app.string.player_control_chapters')
    case PlayerControlId.ASPECT:
      return $r('app.string.player_control_aspect')
    case PlayerControlId.ROTATION_LOCK:
      return $r('app.string.player_control_rotation_lock')
    case PlayerControlId.PREVIOUS:
      return $r('app.string.hicar_previous')
    case PlayerControlId.PLAY_PAUSE:
      return $r('app.string.player_control_play_pause')
    case PlayerControlId.NEXT:
      return $r('app.string.hicar_next')
    case PlayerControlId.CAST:
      return $r('app.string.player_control_cast')
    case PlayerControlId.SPEED:
      return $r('app.string.speed')
    case PlayerControlId.PLAYLIST:
      return $r('app.string.hicar_playlist')
    case PlayerControlId.ROTATE:
      return $r('app.string.player_control_rotate')
    case PlayerControlId.SCREENSHOT:
      return $r('app.string.player_control_screenshot')
    case PlayerControlId.LOCK_SCREEN:
      return $r('app.string.player_control_lock_screen')
    default:
      return $r('app.string.setting')
  }
}

export function playerControlIcon(id: PlayerControlId): Resource {
  switch (id) {
    case PlayerControlId.PICTURE_IN_PICTURE:
      return $r('sys.symbol.rectangle_portrait_filled_on_rectangle_portrait')
    case PlayerControlId.DANMAKU:
      return $r('sys.symbol.barrage_setting')
    case PlayerControlId.SUBTITLES:
      return $r('sys.symbol.textformat_size_square')
    case PlayerControlId.VIDEO_TRACK:
      return $r('sys.symbol.video')
    case PlayerControlId.AUDIO_TRACK:
      return $r('sys.symbol.opticaldisc')
    case PlayerControlId.CHAPTERS:
      return $r('sys.symbol.list_bullet')
    case PlayerControlId.ASPECT:
      return $r('sys.symbol.rectangle')
    case PlayerControlId.ROTATION_LOCK:
      return $r('sys.symbol.rotate_left')
    case PlayerControlId.PREVIOUS:
      return $r('sys.symbol.backward_end_fill')
    case PlayerControlId.PLAY_PAUSE:
      return $r('sys.symbol.play_fill')
    case PlayerControlId.NEXT:
      return $r('sys.symbol.forward_end_fill')
    case PlayerControlId.CAST:
      return $r('sys.symbol.mirror_projection')
    case PlayerControlId.SPEED:
      return $r('sys.symbol.video_speed')
    case PlayerControlId.PLAYLIST:
      return $r('sys.symbol.music_note_list')
    case PlayerControlId.ROTATE:
      return $r('sys.symbol.fullscreen')
    case PlayerControlId.SCREENSHOT:
      return $r('sys.symbol.camera')
    case PlayerControlId.LOCK_SCREEN:
      return $r('sys.symbol.lock_open_fill')
    default:
      return $r('sys.symbol.gearshape')
  }
}
