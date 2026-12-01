import { Binding } from '@kit.ArkUI'
import Preferences from '../../database/Preferences'
import DlpAntiPeepUtil from '../../utils/DlpAntiPeepUtil'
import { Setting } from '../../utils/ObservedUtil'
import { PathUtils } from '../../utils/PathUtils'
import { SettingsClickItem } from '../SettingComponent/SettingsClickItem'
import { SettingsMenuItemBuilder } from '../SettingComponent/SettingsMenuItem'
import { SettingsToggleItemBuilder } from '../SettingComponent/SettingsToggleItem'
import ToolsUtil from '../../utils/ToolsUtil'

@Builder
export function PrivacySpaceSettingsBuilder(authModeLabels: Binding<ResourceStr[]>, authModeSelected: Binding<number>,
  onAuthModeChange: (index: number) => void, onResetPassword: () => void, onOpenMissingVideos: () => void) {
  Column() {
    SettingsClickItem({
      symbol: $r('sys.symbol.lock'),
      message: ToolsUtil.getStringResource($r('app.string.reset_password').id),
      onPress: onResetPassword
    })

    SettingsMenuItemBuilder({
      symbol: $r('sys.symbol.lock_shield'),
      message: $r('app.string.privacy_auth_mode_title'),
      list: authModeLabels.value,
      selected: authModeSelected.value,
      onChange: onAuthModeChange
    })

    SettingsToggleItemBuilder({
      symbol: $r('sys.symbol.checkmark_shield'),
      message: ToolsUtil.getStringResource($r('app.string.show_entry_in_settings').id),
      enable: Setting.showSettingPageEntry,
      onChange: (checked: boolean) => {
        Setting.showSettingPageEntry = checked
        Preferences.saveShowSettingPageEntry(PathUtils.appContext!, Setting.showSettingPageEntry)
      }
    })

    SettingsToggleItemBuilder({
      symbol: $r('sys.symbol.arrow_up_left_and_arrow_down_right'),
      message: ToolsUtil.getStringResource($r('app.string.entry_gesture_hint').id),
      enable: Setting.allowGestureEntry,
      onChange: (checked: boolean) => {
        Setting.allowGestureEntry = checked
        Preferences.saveAllowGestureEntry(PathUtils.appContext!, Setting.allowGestureEntry)
      }
    })

    SettingsToggleItemBuilder({
      symbol: $r('sys.symbol.private_browsing_mode'),
      message: ToolsUtil.getStringResource($r('app.string.ai_privacy_antipeep').id),
      enable: Setting.enableAiPrivacyAntiPeep,
      onChange: (checked: boolean) => {
        Setting.enableAiPrivacyAntiPeep = checked
        Preferences.saveEnableAiPrivacyAntiPeep(PathUtils.appContext!, Setting.enableAiPrivacyAntiPeep)
        if (checked) {
          DlpAntiPeepUtil.checkDlpAntiPeepStatus()
        } else {
          DlpAntiPeepUtil.closeDlpAntiPeepStatus()
        }
      }
    })

    SettingsClickItem({
      symbol: $r('sys.symbol.staroflife_rectangle'),
      message: ToolsUtil.getStringResource($r('app.string.missing_videos_here').id),
      onPress: onOpenMissingVideos
    })

    Column({ space: 8 }) {
      Text($r('app.string.cleanup_tip_title'))
        .fontSize(20).fontWeight(FontWeight.Medium)
      Text($r('app.string.cleanup_tip_desc'))
        .fontSize(15)
    }
    .padding(15)
    .alignItems(HorizontalAlign.Start)
    .borderRadius(16)
    .width('100%')
    .backgroundColor($r('app.color.start_window_background_blur'))
    .margin({ top: 10 })
  }.width('100%').height('100%').padding({ left: 16, right: 16 })
}
