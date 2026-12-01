import { SettingsToggleItemBuilder } from '../../component/SettingComponent/SettingsToggleItem'
import { SettingsClickItem } from '../../component/SettingComponent/SettingsClickItem'
import { formProvider } from '@kit.FormKit'
import { deviceInfo, SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit'
import { VIDEO_FORM_ABILITY, VIDEO_FORM_NAME, VideoFormData } from '../../forms/VideoFormData'
import ToolsUtil from '../../utils/ToolsUtil'
import { userData } from '../../component/common/UserLoginComponent'
import Preferences from '../../database/Preferences'
import { MediaSmartGestureSession } from '../../utils/MediaSmartGestureUtil'
import KnockShareUtil from '../../utils/KnockShareUtil'
import { SafeHeight, Setting } from '../../utils/ObservedUtil'
import { PathUtils } from '../../utils/PathUtils'
import { LengthMetrics } from '@kit.ArkUI'
import { hdsMaterial, HdsNavDestination, ScrollEffectType } from '@kit.UIDesignKit'

@ComponentV2
export struct HarmonyFeaturePage {
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack()
  private listScroller: Scroller = new Scroller()

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  build() {
    HdsNavDestination() {
      List({ scroller: this.listScroller }) {

        if (canIUse('SystemCapability.Ability.Form') &&
          ['phone', 'tablet', '2in1'].includes(deviceInfo.deviceType)) {
          ListItem() {
            SettingsClickItem({
              message: $r('app.string.video_form_setting'),
              onPress: () => this.openDesktopCards()
            })
          }
        }

        if (KnockShareUtil.isSupported()) {
          ListItem() {
            Column() {
              SettingsToggleItemBuilder({
                symbol: $r('sys.symbol.cheers'),
                message: $r('app.string.feature_tap_share'),
                enable: Setting.knockShareEnabled,
                onChange: (checked: boolean) => {
                  Setting.knockShareEnabled = checked
                  Preferences.saveKnockShareEnabled(PathUtils.appContext!, checked)
                }
              })
              Text($r('app.string.feature_tap_share_desc'))
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .padding({ left: 16, right: 16, bottom: 12 })
            }
          }
        }

        if (canIUse('SystemCapability.MultimodalAwareness.Motion')) {
          ListItem() {
            Column() {
              SettingsToggleItemBuilder({
                symbol: $r('sys.symbol.hand_draw'),
                message: $r('app.string.feature_grip_posture'),
                enable: Setting.gripPostureEnabled,
                onChange: (checked: boolean) => {
                  Setting.gripPostureEnabled = checked
                  Preferences.saveGripPostureEnabled(PathUtils.appContext!, checked)
                }
              })
              Text($r('app.string.feature_grip_posture_desc'))
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .padding({ left: 16, right: 16, bottom: 12 })
            }
          }
        }

        if (MediaSmartGestureSession.isSupported()) {
          ListItem() {
            Column() {
              SettingsToggleItemBuilder({
                symbol: $r('sys.symbol.hand_point_up_tap'),
                message: $r('app.string.feature_smart_gesture'),
                tag: 'VIP',
                enable: Setting.smartGestureEnabled,
                itemEnabled: userData.isVip,
                onChange: (checked: boolean) => {
                  Setting.smartGestureEnabled = checked
                  Preferences.saveSmartGestureEnabled(PathUtils.appContext!, checked)
                }
              })
              Text(
                $r('app.string.feature_smart_gesture_desc'))
                .fontSize(12)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .padding({ left: 16, right: 16, bottom: 12 })
            }
          }
        }
      }
      .align(Alignment.Top)
      .borderRadius(16)
      .margin({ left: 16, right: 16 })
      .clip(false)
      .scrollBar(BarState.Off)
      .height('100%')
      .width('95%')
      .layoutWeight(1)
      .contentEndOffset(SafeHeight.bottomSafeHeight)
    }
    .hideToolBar(true)
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      padding: { start: LengthMetrics.vp(5), end: LengthMetrics.vp(5) },
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR,
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(20)
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        },
        originalStyle: {
          backgroundStyle: {
            backgroundColor: $r('sys.color.ohos_id_color_background'),
          },
          contentStyle: {
            titleStyle: {
              mainTitleColor: $r('sys.color.font_primary'),
              subTitleColor: $r('sys.color.font_secondary')
            },
            menuStyle: {
              backgroundColor: $r('sys.color.comp_background_tertiary'),
              iconColor: $r('sys.color.icon_primary')
            },
            backIconStyle: {
              backgroundColor: $r('sys.color.comp_background_tertiary'),
              iconColor: $r('sys.color.icon_primary')
            }
          }
        },
        scrollEffectStyle: {
          backgroundStyle: {
            backgroundColor: $r('sys.color.ohos_id_color_background_transparent'),
          },
          contentStyle: {
            titleStyle: {
              mainTitleColor: $r('sys.color.font_primary'),
              subTitleColor: $r('sys.color.font_secondary')
            },
            menuStyle: {
              backgroundColor: $r('sys.color.comp_background_tertiary'),
              iconColor: $r('sys.color.icon_primary')
            },
            backIconStyle: {
              backgroundColor: $r('sys.color.comp_background_tertiary'),
              iconColor: $r('sys.color.icon_primary')
            }
          }
        }
      },
      content: {
        title: {
          mainTitle: $r('app.string.settings_harmony'),
        }
      },
    })
    .backgroundColor($r('app.color.start_window_background'))
    .backgroundImage(
      Setting.backgroundDropBlur > 0 && Setting.backgroundBlurImageSrc.length > 0 ? Setting.backgroundBlurImageSrc :
        Setting.backgroundImageSrc, ImageRepeat.NoRepeat)
    .backgroundImageSize(ImageSize.Cover)
    .backgroundImagePosition(Alignment.Center)
    .hideBackButton(false)
    .bindToScrollable([this.listScroller])
  }

  private openDesktopCards(): void {
    const context = PathUtils.appContext
    if (!context) {
      return
    }
    try {
      VideoFormData.save(context, Preferences.getRecentPlay(context, true), true)
      formProvider.openFormManager({
        bundleName: context.applicationInfo.name,
        abilityName: VIDEO_FORM_ABILITY,
        parameters: {
          'ohos.extra.param.key.form_dimension': 2,
          'ohos.extra.param.key.form_name': VIDEO_FORM_NAME,
          'ohos.extra.param.key.module_name': 'entry'
        }
      })
    } catch (_) {
      ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.card_open_failed').id))
    }
  }
}
