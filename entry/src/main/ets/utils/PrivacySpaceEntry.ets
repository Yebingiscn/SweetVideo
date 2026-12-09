import { userAuth } from '@kit.UserAuthenticationKit'
import NavigationAddress from '../common/NavigationCommon'
import { PrivacyAuthMode } from '../common/enum/PrivacyAuthMode'
import Preferences from '../database/Preferences'
import BiometricAccessUtil from './BiometricAccessUtil'
import { PathUtils } from './PathUtils'
import ToolsUtil from './ToolsUtil'

export async function openPrivacySpaceWithBiometrics(pathStack: NavPathStack,
  onPasswordMissing?: () => void): Promise<void> {
  const context = PathUtils.appContext!
  if (!Preferences.getPassword(context)) {
    onPasswordMissing?.()
    return
  }

  const mode = Preferences.getPrivacyAuthMode(context)
  if (mode !== PrivacyAuthMode.PASSWORD) {
    if (canIUse('SystemCapability.UserIAM.UserAuth.Core')) {
      const preferredType = mode === PrivacyAuthMode.FACE ?
        userAuth.UserAuthType.FACE : userAuth.UserAuthType.FINGERPRINT
      if (await BiometricAccessUtil.startUserAuthWithFallback(preferredType)) {
        pathStack.replacePathByName(NavigationAddress.PRIVACY_SPACE, null)
        return
      }
    }
  }

  ToolsUtil.showToast(ToolsUtil.getStringResource($r('app.string.privacy_enter_via_password').id))
}
