import NavigationAddress from '../../common/NavigationCommon'
import { EditPasswordDialog } from '../../component/Dialog/EditPasswordDialog'
import { PathUtils } from '../../utils/PathUtils'
import ToolsUtil from '../../utils/ToolsUtil'
import { ImageFancyModifier } from '../../common/AttributeModifierConfig'
import { SettingsClickItem } from '../../component/SettingComponent/SettingsClickItem'
import Preferences from '../../database/Preferences'
import BiometricAccessUtil from '../../utils/BiometricAccessUtil'
import { SafeHeight, Setting } from '../../utils/ObservedUtil'
import { PrivacyAuthMode } from '../../common/enum/PrivacyAuthMode'
import { userAuth } from '@kit.UserAuthenticationKit'
import { LengthMetrics, uiMaterial } from '@kit.ArkUI'
import { hdsMaterial, HdsNavDestination, ScrollEffectType } from '@kit.UIDesignKit'
import { IapVerifyUtil } from '../../utils/IapVerifyUtil'
import { userData } from '../../component/common/UserLoginComponent'
import { SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit'
import { MaterialCapability } from '../../common/MaterialCapability'

@ComponentV2
export struct SettingsPage { //设置页
  @Local passwd: string = 'passwd'
  @Local showVipPage: boolean = true
  @Consumer('pathStack') pathStack: NavPathStack = new NavPathStack()
  editPasswdDialogController: CustomDialogController = new CustomDialogController({
    builder: EditPasswordDialog({
      confirm: (passwd: string | undefined) => {
        if (!passwd || passwd.trim() == '') {
          return
        }
        this.passwd = passwd
        ToolsUtil.savePwd(PathUtils.appContext!, passwd)
        ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.set_passwd_tip').id),
          ToolsUtil.TOAST_LONG_MS)
        this.pathStack.replacePathByName(NavigationAddress.PRIVACY_SPACE, { "needGotoSetting": true })
      },
    }), cornerRadius: 20, systemMaterial: MaterialCapability.hdsSupported ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK
    }) : undefined
  })
  private listScroller: Scroller = new Scroller()

  async aboutToAppear(): Promise<void> {
    this.showVipPage = await IapVerifyUtil.queryEnvironmentStatus()
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  build() {
    HdsNavDestination() {
      List({ scroller: this.listScroller }) {
        if (this.showVipPage) {
          ListItem() {
            if (userData.isVip) {
              Button({ type: ButtonType.Normal, stateEffect: true }) {
                Row({ space: 12 }) {
                  Image(userData.userAvatar || $r('app.media.Foreground'))
                    .attributeModifier(new ImageFancyModifier(22, 42, 42))
                  Text(userData.isLogin ?
                    (userData.nickName || ToolsUtil.getStringResource($r('app.string.logged_in').id)) :
                    ToolsUtil.getStringResource($r('app.string.not_logged_in').id))
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(Color.White)
                    .textOverflow({ overflow: TextOverflow.MARQUEE })
                    .maxLines(1)
                    .layoutWeight(1)
                    .constraintSize({ maxWidth: '80%' })

                  Row({ space: 4 }) {
                    SymbolGlyph($r('sys.symbol.diamond'))
                      .fontSize(18)
                      .fontColor(['#ffd87c'])
                    Text('VIP')
                      .fontSize(20)
                      .fontColor('#ffd87c')
                      .fontWeight(FontWeight.Bold)
                  }
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
              }
              .height(78)
              .borderRadius(16)
              .padding({ left: 14, right: 14 })
              .margin({ bottom: 5 })
              .linearGradient({
                direction: GradientDirection.Right,
                colors: userData.isVip ?
                  [['#FFD87C', 0], [$r('app.color.main_color'), 1]] :
                  [[$r('app.color.main_color'), 0], [$r('app.color.sweet_music_color'), 1]]
              })
              .shadow({
                radius: 6,
                color: userData.isVip ? '#33ffd87c' : $r('app.color.shadow_color'),
                offsetX: 0,
                offsetY: 2
              })
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
              .onClick(() => {
                this.pathStack.pushPathByName(NavigationAddress.VIP_PAGE, true)
              })
            } else {
              SettingsClickItem({
                symbol: $r('sys.symbol.crown_fill'),
                message: $r('app.string.get_vip'),
                onPress: () => {
                  this.pathStack.pushPathByName(NavigationAddress.VIP_PAGE, true)
                }
              })
            }
          }
        }

        if (Setting.showSettingPageEntry) {
          ListItem() {
            SettingsClickItem({
              symbol: $r('sys.symbol.lock'),
              message: $r('app.string.privacy_space'),
              onPress: async () => {
                this.passwd = Preferences.getPassword(PathUtils.appContext!)
                if (this.passwd.length === 0) {
                  this.editPasswdDialogController.open()
                  return
                }
                const authMode = Preferences.getPrivacyAuthMode(PathUtils.appContext!)
                if (authMode === PrivacyAuthMode.PASSWORD) {
                  ToolsUtil.showToast(
                    ToolsUtil.getStringResource($r('app.string.privacy_enter_via_password').id))
                  return
                }
                const preferredAuthType = authMode === PrivacyAuthMode.FACE ?
                  userAuth.UserAuthType.FACE : userAuth.UserAuthType.FINGERPRINT
                const isSuccess = await BiometricAccessUtil.startUserAuthWithFallback(preferredAuthType)
                if (isSuccess) {
                  this.pathStack.replacePathByName(NavigationAddress.PRIVACY_SPACE, null)
                  return
                }
                ToolsUtil.showToast(
                  ToolsUtil.getStringResource($r('app.string.privacy_enter_via_password').id))
              }
            })
          }
        }

        ListItem() {
          SettingsClickItem({
            symbol: $r('sys.symbol.square_and_pencil'),
            message: $r('app.string.settings_appearance'),
            onPress: () => {
              this.pathStack.pushPathByName(NavigationAddress.INTERFACE_SETTING_PAGE, true)
            }
          })
        }

        ListItem() {
          SettingsClickItem({
            symbol: $r('sys.symbol.paintpalette'),
            message: $r('app.string.personalize_title'),
            onPress: () => {
              this.pathStack.pushPathByName(NavigationAddress.PERSONALIZE_SETTING_PAGE, true)
            }
          })
        }

        ListItem() {
          SettingsClickItem({
            symbol: $r('sys.symbol.play_round_rectangle'),
            message: $r('app.string.settings_playback'),
            onPress: () => {
              this.pathStack.pushPathByName(NavigationAddress.PLAYER_SETTING_PAGE, true)
            }
          })
        }

        ListItem() {
          SettingsClickItem({
            symbol: $r('sys.symbol.engine_combustion'),
            message: $r('app.string.settings_engine'),
            onPress: () => {
              this.pathStack.pushPathByName(NavigationAddress.ENGINE_SETTING_PAGE, true)
            }
          })
        }

        ListItem() {
          SettingsClickItem({
            symbol: $r('sys.symbol.textformat_size_square'),
            message: $r('app.string.settings_subtitle_style'),
            onPress: () => {
              this.pathStack.pushPathByName(NavigationAddress.SUBTITLE_SETTING_PAGE, true)
            }
          })
        }

        ListItem() {
          SettingsClickItem({
            symbol: $r('sys.symbol.HarmonyOS'),
            message: $r('app.string.settings_harmony'),
            onPress: () => {
              this.pathStack.pushPathByName(NavigationAddress.HARMONY_FEATURE_PAGE, true)
            }
          })
        }

        ListItem() {
          SettingsClickItem({
            symbol: $r('sys.symbol.square_grid_2x2'),
            message: $r('app.string.settings_more'),
            onPress: () => {
              this.pathStack.pushPathByName(NavigationAddress.MORE_SETTING_PAGE, true)
            }
          })
        }
      }
      .clip(false)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true }) // 滚动边缘效果
      .chainAnimation(true)
      .borderRadius(16)
      .margin({ left: 16, right: 16 })
      .contentEndOffset(SafeHeight.bottomSafeHeight + 16)
      .scrollBar(BarState.Off)
      .height('100%')
      .width('95%')
      .layoutWeight(1)
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      padding: { start: LengthMetrics.vp(5), end: LengthMetrics.vp(5) },
      style: {
        // 设置导航组件标题栏样式，推荐使用默认样式
        // 标题栏动态模糊样式，包括是否使能滚动动态模糊，动态模糊类型，动态模糊生效的滚动距离等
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
          // 内容区滚动前初始样式设置
          backgroundStyle: {
            // 标题栏背板样式设置
            backgroundColor: $r('sys.color.ohos_id_color_background'),
          },
          contentStyle: {
            // 标题栏内容区样式设置，包括标题区域，菜单区域，返回按钮区域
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
          // 内容区滚动超过blurEffectiveEndOffset后样式设置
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
          mainTitle: $r('app.string.setting'),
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
    .bindToScrollable([this.listScroller]) // 绑定导航组件和可滚动容器组件
  }
}
