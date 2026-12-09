import { display, window } from '@kit.ArkUI'
import { PathUtils } from './PathUtils'
import { salmonLogger } from 'salmonlogger'
import { DARK_MODE_BAR_COLOR, LIGHT_MODE_BAR_COLOR } from '../common/Constants'
import { Pc, SafeHeight } from './ObservedUtil'
import { deviceInfo, settings, SuppressWarnings, SuppressWarningsType } from '@kit.BasicServicesKit'
import { ConfigurationConstant } from '@kit.AbilityKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { HiCar } from './HiCarUtil'

const TAG = 'WindowUtil'

// 用于设置窗口状态
export class WindowUtil {
  public static windowClass: window.Window | null = null
  public static deviceHeight: number = 0
  public static deviceWidth: number = 0
  private static instance: WindowUtil
  private static windowStage?: window.WindowStage
  private static isInit: boolean = false
  private static trackedWindowStatus: window.WindowStatusType = window.WindowStatusType.FLOATING
  private static previousTrackedWindowStatus: window.WindowStatusType = window.WindowStatusType.FLOATING
  private static lastStatusChangeTime: number = 0
  private static playbackTitleButtonsOwner?: Object
  private static originalTitleButtonStyle?: window.DecorButtonStyle

  public static getInstance() {
    if (!WindowUtil.instance) {
      WindowUtil.instance = new WindowUtil()
    }
    return WindowUtil.instance
  }

  public static async getWindow() {
    return await window.getLastWindow(PathUtils.appContext!)?.catch(() => {
      salmonLogger.addLog(TAG, 'window error', true)
      return undefined
    })
  }

  public static async getWindowsStatus(windowClass: Promise<window.Window | undefined>):
    Promise<window.WindowStatusType | undefined> {
    if (canIUse('SystemCapability.Window.SessionManager')) {
      try {
        return (await windowClass)?.getWindowStatus()
      } catch (error) {
        salmonLogger.addLog(TAG, 'get windows status error', true)
        return undefined
      }
    }
    return undefined
  }

  public static async setLandscapeMultiWindow(windowClass: Promise<window.Window | undefined>, enable: boolean) {
    if (canIUse("SystemCapability.Window.SessionManager")) {
      if (windowClass) {
        const win = await windowClass
        const operation = enable ? win?.enableLandscapeMultiWindow().catch(() => {
          salmonLogger.addLog(TAG, 'enableLandscapeMultiWindow error', true)
        }) : win?.disableLandscapeMultiWindow().catch(() => {
          salmonLogger.addLog(TAG, 'disableLandscapeMultiWindow error', true)
        })
        operation?.then(() => {
          AppStorage.setOrCreate('enableLandscapeMultiWindow', enable)
        })?.catch(() => {
          salmonLogger.addLog(TAG, `${enable ? 'enable' : 'disable'}LandscapeMultiWindow error`, true)
        })
      }
    }
  }

  public static async enableLandscapeMultiWindow(windowClass: Promise<window.Window | undefined>) {
    if (HiCar.enabled) {
      return
    }
    await WindowUtil.setLandscapeMultiWindow(windowClass, true)
  }

  public static async disableLandscapeMultiWindow(windowClass: Promise<window.Window | undefined>) {
    if (HiCar.enabled) {
      return
    }
    await WindowUtil.setLandscapeMultiWindow(windowClass, false)
  }

  public static async fullScreenOperate(screen_height: number, screen_width: number,
    windowClass: Promise<window.Window | undefined>, rotationLocked?: boolean): Promise<window.Orientation | undefined> {
    if (HiCar.enabled) {
      return undefined
    }
    if (canIUse('SystemCapability.Window.SessionManager')) {
      if (Pc.pcMode) {
        const timeSinceLastChange = Date.now() - WindowUtil.lastStatusChangeTime
        if (WindowUtil.previousTrackedWindowStatus !== window.WindowStatusType.FLOATING &&
          WindowUtil.trackedWindowStatus === window.WindowStatusType.FLOATING &&
          timeSinceLastChange < 500) {
          return undefined
        }
        switch (WindowUtil.trackedWindowStatus) {
          case window.WindowStatusType.FLOATING:
            await WindowUtil.maximize(windowClass)
            return undefined
          case window.WindowStatusType.MAXIMIZE:
          case window.WindowStatusType.FULL_SCREEN:
            await WindowUtil.recover(windowClass)
            return undefined
          default:
            return undefined
        }
      }
      switch (await WindowUtil.getWindowsStatus(windowClass)) {
        case window.WindowStatusType.FLOATING:
          AppStorage.get('enableLandscapeMultiWindow') ? WindowUtil.disableLandscapeMultiWindow(windowClass) :
            WindowUtil.enableLandscapeMultiWindow(windowClass)
          return undefined
        case window.WindowStatusType.MAXIMIZE:
        case window.WindowStatusType.FULL_SCREEN:
        case window.WindowStatusType.UNDEFINED:
        default:
          return WindowUtil.getWindowOrientation(screen_height, screen_width, rotationLocked)
      }
    }
    return undefined
  }

  public static isPortrait(width: number, height: number): boolean {
    return height > width
  }

  public static isLongPortrait(width: number, height: number): boolean {
    return height / width > 1.4
  }

  public static getWindowOrientation(screen_height: number, screen_width: number,
    rotationLocked?: boolean): window.Orientation {
    const portrait = WindowUtil.isPortrait(screen_width, screen_height)
    if (rotationLocked === undefined) {
      return portrait ? window.Orientation.AUTO_ROTATION_LANDSCAPE : window.Orientation.AUTO_ROTATION_RESTRICTED
    }
    if (rotationLocked) {
      return portrait ? window.Orientation.LANDSCAPE : window.Orientation.PORTRAIT
    }
    return portrait ? window.Orientation.USER_ROTATION_LANDSCAPE : window.Orientation.USER_ROTATION_PORTRAIT
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  public static getCurrentOrientationPolicy(targetWindow: window.Window, lock: boolean): window.Orientation {
    try {
      const displayId = targetWindow.getWindowProperties().displayId
      const screenOrientation = display.getDisplayByIdSync(displayId).orientation
      const orientation = targetWindow.convertOrientationAndRotation(window.RotationInfoType.DISPLAY_ORIENTATION,
        window.RotationInfoType.WINDOW_ORIENTATION, screenOrientation)
      // 窗口转换结果 0–3 依次对应正竖、反横、反竖、正横。
      switch (orientation) {
        case 0:
          return lock ? window.Orientation.PORTRAIT : window.Orientation.USER_ROTATION_PORTRAIT
        case 1:
          return lock ? window.Orientation.LANDSCAPE_INVERTED : window.Orientation.USER_ROTATION_LANDSCAPE_INVERTED
        case 2:
          return lock ? window.Orientation.PORTRAIT_INVERTED : window.Orientation.USER_ROTATION_PORTRAIT_INVERTED
        case 3:
          return lock ? window.Orientation.LANDSCAPE : window.Orientation.USER_ROTATION_LANDSCAPE
      }
    } catch (error) {
      salmonLogger.addLog(TAG, `读取当前窗口方向失败：${error}`, true)
    }
    return lock ? window.Orientation.LOCKED : window.Orientation.AUTO_ROTATION_RESTRICTED
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  public static async exitFullScreen(windowClass: Promise<window.Window | undefined>,
    screenWidth: number, screenHeight: number, rotationLocked: boolean): Promise<void> {
    if (HiCar.enabled || !canIUse('SystemCapability.Window.SessionManager')) {
      return
    }
    const win = await windowClass
    if (!win) {
      return
    }
    try {
      if (Pc.pcMode) {
        const status = win.getWindowStatus()
        if (status === window.WindowStatusType.MAXIMIZE || status === window.WindowStatusType.FULL_SCREEN) {
          await win.recover()
        }
      } else if (AppStorage.get<boolean>('enableLandscapeMultiWindow')) {
        await WindowUtil.disableLandscapeMultiWindow(windowClass)
      } else if (screenWidth > screenHeight) {
        await win.setPreferredOrientation(rotationLocked ? window.Orientation.PORTRAIT :
          window.Orientation.AUTO_ROTATION_RESTRICTED)
      }
    } catch (error) {
      salmonLogger.addLog(TAG, '退出全屏失败: ' + (error as Error).message, true)
    }
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  public static setBarColor(color: string) {
    WindowUtil.windowClass?.setWindowSystemBarProperties({
      statusBarContentColor: color
    }).catch(() => {
      salmonLogger.addLog(TAG, 'setBarColor error', true)
    })
  }

  public static recoveryBarColor() {
    const currentColorMode = AppStorage.get('currentColorMode') as number
    if (currentColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
      WindowUtil.setBarColor(LIGHT_MODE_BAR_COLOR)
    } else if (currentColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
      WindowUtil.setBarColor(DARK_MODE_BAR_COLOR)
    } else {
      salmonLogger.addLog(TAG, 'currentColorMode is not valid', true)
    }
  }

  public static async maximize(windowClass: Promise<window.Window | undefined>): Promise<void> {
    if (canIUse('SystemCapability.Window.SessionManager')) {
      try {
        if (WindowUtil.trackedWindowStatus === window.WindowStatusType.FLOATING ||
          WindowUtil.trackedWindowStatus === window.WindowStatusType.MAXIMIZE) {
          (await windowClass)?.maximize()
            .then(() => {
              salmonLogger.addLog(TAG, 'test Succeed in maximizing the window.', false)
            })
            ?.catch((err: BusinessError) => {
              hilog.error(0x0000, 'testTag',
                `test Failed to maximize the window. Code: ${err.code}, message: ${err.message}`,
                JSON.stringify(err) ?? '')
            })
        }
      } catch (error) {
        salmonLogger.addLog(TAG, 'maximize error', true)
      }
    }
  }

  public static async recover(windowClass: Promise<window.Window | undefined>): Promise<void> {
    if (canIUse('SystemCapability.Window.SessionManager')) {
      try {
        if (WindowUtil.trackedWindowStatus === window.WindowStatusType.FULL_SCREEN ||
          WindowUtil.trackedWindowStatus === window.WindowStatusType.MAXIMIZE) {
          (await windowClass)?.recover()
            .then(() => {
              salmonLogger.addLog(TAG, 'test Succeed in recovering the window.', false)
            })
            ?.catch((err: BusinessError) => {
              salmonLogger.addLog(TAG, `test Failed to recover the window. Code: ${err.code}, message: ${err.message}`,
                true)
            })
        }
      } catch (error) {
        salmonLogger.addLog(TAG, 'recover error', true)
      }
    }
  }

  public static setWindowStage(windowStage: window.WindowStage): void {
    WindowUtil.windowStage = windowStage
    WindowUtil.windowStage.getMainWindow((err, windowClass: window.Window) => {
      if (err.code) {
        salmonLogger.addLog(TAG, `Failed to obtain the main window. Code:${err.code}, message:${err.message}`, true)
        return
      }
      try {
        const properties = windowClass.getWindowProperties()
        let area: window.AvoidArea = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM)
        let naviBarArea: window.AvoidArea =
          windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR)
        AppStorage.setOrCreate('deviceWidth', properties.windowRect.width)
        AppStorage.setOrCreate('deviceHeight', properties.windowRect.height)
        AppStorage.setOrCreate('statusBarHeight', area.topRect.height)
        AppStorage.setOrCreate('navBarHeight', naviBarArea.bottomRect.height)
      } catch (error) {
        salmonLogger.addLog(TAG, 'window error', true)
      }
    })
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  public static async init(context: Context) {
    if (WindowUtil.isInit) {
      return
    }
    try {
      WindowUtil.windowClass = await window.getLastWindow(context)
      WindowUtil.isInit = true
      await WindowUtil.windowClass.setWindowLayoutFullScreen(true)
      if (canIUse('SystemCapability.Window.SessionManager')) {
        WindowUtil.windowClass.setWindowDecorVisible(false)
        if (canIUse('SystemCapability.Applications.Settings.Core')) {
          settings.registerKeyObserver(context, 'window_pcmode_switch_status',
            settings.domainName.USER_PROPERTY, () => WindowUtil.updatePCMode(context))
        }
      }
      WindowUtil.updatePCMode(context)
      WindowUtil.updateAvoidArea(WindowUtil.windowClass)
      const windowRect = WindowUtil.windowClass.getWindowProperties().windowRect
      WindowUtil.updateScreenSize(windowRect.width, windowRect.height)
      WindowUtil.getScreenSize()
      WindowUtil.windowClass.on('windowSizeChange', (size) => {
        WindowUtil.updateScreenSize(size.width, size.height)
        WindowUtil.updateAvoidArea(WindowUtil.windowClass!)
      })
      WindowUtil.windowClass.on('avoidAreaChange', () => {
        WindowUtil.updateAvoidArea(WindowUtil.windowClass!)
      })
      WindowUtil.windowClass.on('keyboardHeightChange', (height) => {
        if (height == 0) {
          AppStorage.setOrCreate('main_blur', 0)
        }
      })
      if (canIUse('SystemCapability.Window.SessionManager')) {
        try {
          WindowUtil.trackedWindowStatus =
            WindowUtil.windowClass.getWindowStatus() ?? window.WindowStatusType.FLOATING
        } catch (e) {
          WindowUtil.trackedWindowStatus = window.WindowStatusType.FLOATING
        }
        WindowUtil.windowClass.on('windowStatusChange', (status: window.WindowStatusType) => {
          WindowUtil.previousTrackedWindowStatus = WindowUtil.trackedWindowStatus
          WindowUtil.trackedWindowStatus = status
          WindowUtil.lastStatusChangeTime = Date.now()
          WindowUtil.updateAvoidArea(WindowUtil.windowClass!)
        })
        try {
          WindowUtil.windowClass.on('windowTitleButtonRectChange', (rect: window.TitleButtonRect): void => {
            WindowUtil.updateAvoidArea(WindowUtil.windowClass!, rect)
          })
        } catch (error) {
          salmonLogger.addLog(TAG, '监听窗口三键区域失败，错误码 ' + (error as BusinessError).code, true)
        }
      }
    } catch (error) {
      salmonLogger.addLog(TAG, 'Window initialization error', true)
    }
  }

  public static setKeepScreenStatus(context: Context, isOn: boolean) {
    window.getLastWindow(context).then((windowClass) => {
      windowClass.setWindowKeepScreenOn(isOn)?.catch(() => {
        salmonLogger.addLog(TAG, 'setWindowKeepScreenOn error', true)
      })
    })?.catch(() => {
      salmonLogger.addLog(TAG, 'getLastWindow error', true)
    })
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  public static setBarState(context: Context, status: boolean, navigationIndicator: boolean) {
    if (HiCar.enabled) {
      return
    }
    if (canIUse('SystemCapability.Window.SessionManager')) {
      window.getLastWindow(context).then((windowClass) => {
        windowClass.setSpecificSystemBarEnabled('status', status, true)?.catch(() => {
          salmonLogger.addLog(TAG, 'status error', true)
        })
        windowClass.setSpecificSystemBarEnabled('navigationIndicator', navigationIndicator, true)?.catch(() => {
          salmonLogger.addLog(TAG, 'navigationIndicator error', true)
        })
      })?.catch(() => {
        salmonLogger.addLog(TAG, 'setBarState error', true)
      })
    }
  }

  static async minimizeClick(context: Context) {
    try {
      let windowClass = await window.getLastWindow(context)
      windowClass.minimize((err: BusinessError) => {
        const errCode: number = err.code
        if (errCode) {
          salmonLogger.addLog(TAG, `Failed to minimize the window. Code: ${err.code}, message: ${err.message}`, true)
          return
        }
      })
    } catch (error) {
      salmonLogger.addLog(TAG, 'minimizeClick error', true)
    }
  }

  private static getScreenSize() {
    try {
      let displayClass = display.getDefaultDisplaySync()
      // 获取屏幕宽度（单位：px）
      WindowUtil.deviceWidth = displayClass.width
      // 获取屏幕高度（单位：px）
      WindowUtil.deviceHeight = displayClass.height
    } catch (error) {
      salmonLogger.addLog(TAG, 'getScreenSize error', true)
    }
  }

  public static setPlaybackTitleButtons(owner: Object, visible: boolean): void {
    if (visible) {
      WindowUtil.playbackTitleButtonsOwner = owner
    } else if (WindowUtil.playbackTitleButtonsOwner === owner) {
      WindowUtil.playbackTitleButtonsOwner = undefined
    } else {
      return
    }
    WindowUtil.updateTitleButtonStyle()
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  private static updateTitleButtonStyle(): void {
    const mainWindow = WindowUtil.windowClass
    if (!mainWindow || !canIUse('SystemCapability.Window.SessionManager')) {
      return
    }
    try {
      const original = WindowUtil.originalTitleButtonStyle
      if (WindowUtil.playbackTitleButtonsOwner) {
        if (!original && SafeHeight.titleButtonInset > 0) {
          const style = mainWindow.getDecorButtonStyle()
          mainWindow.setDecorButtonStyle({ colorMode: ConfigurationConstant.ColorMode.COLOR_MODE_DARK })
          WindowUtil.originalTitleButtonStyle = style
          SafeHeight.lightTitleButtons = true
        }
      } else if (original) {
        mainWindow.setDecorButtonStyle(original)
        WindowUtil.originalTitleButtonStyle = undefined
        SafeHeight.lightTitleButtons = false
      }
    } catch (error) {
      salmonLogger.addLog(TAG, '设置窗口三键配色失败，错误码 ' + (error as BusinessError).code, true)
    }
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  private static getTitleButtonInset(mainWindow: window.Window, rect?: window.TitleButtonRect): number {
    if (!canIUse('SystemCapability.Window.SessionManager')) {
      return 0
    }
    try {
      const status = mainWindow.getWindowStatus()
      if ((status !== window.WindowStatusType.FLOATING && status !== window.WindowStatusType.MAXIMIZE &&
        status !== window.WindowStatusType.SPLIT_SCREEN) || (!Pc.pcMode && !mainWindow.isInFreeWindowMode())) {
        return 0
      }
      // TitleButtonRect is in vp and relative to the top-right corner.
      const buttons = rect ?? mainWindow.getTitleButtonRect()
      return buttons.width > 0 && buttons.height > 0 ? Math.max(0, buttons.top + buttons.height) : 0
    } catch (error) {
      salmonLogger.addLog(TAG, '获取窗口三键区域失败，错误码 ' + (error as BusinessError).code, true)
      return 0
    }
  }

  @SuppressWarnings({ rules: [SuppressWarningsType.SYSCAP] })
  private static updateAvoidArea(windowClass: window.Window, titleButtons?: window.TitleButtonRect) {
    const titleButtonInset = WindowUtil.getTitleButtonInset(windowClass, titleButtons)
    SafeHeight.titleButtonInset = titleButtonInset
    WindowUtil.updateTitleButtonStyle()
    try {
      let cutOut = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT)
      let system = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM)
      let nav = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR)
      const uiContext = WindowUtil.windowClass?.getUIContext()
      HiCar.leftInset =
        uiContext?.px2vp(Math.max(cutOut.leftRect.width, system.leftRect.width, nav.leftRect.width)) || 0
      HiCar.rightInset =
        uiContext?.px2vp(Math.max(cutOut.rightRect.width, system.rightRect.width, nav.rightRect.width)) || 0
      HiCar.topInset = uiContext?.px2vp(Math.max(cutOut.topRect.height, system.topRect.height, nav.topRect.height)) || 0
      HiCar.bottomInset =
        uiContext?.px2vp(Math.max(cutOut.bottomRect.height, system.bottomRect.height, nav.bottomRect.height)) || 0
      if (canIUse('SystemCapability.Window.SessionManager')) {
        const topInset = Math.max(uiContext?.px2vp(cutOut.topRect.height * 1.4)!,
          uiContext?.px2vp(system.topRect.height)!, Pc.pcMode ? 0 : windowClass.getWindowDecorHeight())
        SafeHeight.updateTopSafeHeight(topInset)
      }
      SafeHeight.bottomSafeHeight = uiContext?.px2vp(Math.max(nav.bottomRect.height, system.bottomRect.height * 1.4,
        cutOut.bottomRect.height * 1.4)) || 0
    } catch (error) {
      salmonLogger.addLog(TAG, 'updateAvoidArea error', true)
    }
  }

  private static updatePCMode(context: Context) {
    if (canIUse('SystemCapability.Applications.Settings.Core')) {
      switch (settings.getValueSync(context, 'window_pcmode_switch_status', 'false',
        settings.domainName.USER_PROPERTY)) {
        case 'true':
          Pc.pcMode = true
          break
        case 'false':
          if (deviceInfo.deviceType === '2in1') {
            Pc.pcMode = true
            break
          }
          Pc.pcMode = false
          break
      }
    }
  }

  private static updateScreenSize(width: number | undefined, height: number | undefined) {
    try {
      let uiContext = WindowUtil.windowClass?.getUIContext()
      const screen_width =
        uiContext?.px2vp(width || WindowUtil.windowClass?.getWindowProperties().windowRect.width) || 0
      const screen_height =
        uiContext?.px2vp(height || WindowUtil.windowClass?.getWindowProperties().windowRect.height) || 0
      AppStorage.setOrCreate('screen_width', screen_width)
      AppStorage.setOrCreate('screen_height', screen_height)

      WindowUtil.updateListEmpty(AppStorage.get('list_maximum_columns') as number)
    } catch (error) {
      salmonLogger.addLog(TAG, 'windowClass exception', true)
    }
  }

  private static updateListEmpty(maxColumns: number) {
    let list_empty_item: number[] = []
    let list_line =
      Math.max(Math.min(Math.floor((AppStorage.get('screen_width') as number | undefined || 0) / 230), maxColumns + 1),
        AppStorage.get('force_list_style') ? 2 : 1)
    for (let i = 0; i < list_line; i++) {
      list_empty_item.push(i)
    }
    setTimeout(() => {
      AppStorage.setOrCreate('list_line', list_line)
      AppStorage.setOrCreate('list_empty_item', list_empty_item)
    }, 100)
  }
}
