// HuaweiAccount —— Account Kit 登录（@kit.AccountKit authentication）
import { authentication } from '@kit.AccountKit';
import { common } from '@kit.AbilityKit';

export interface HuaweiAccountInfo {
  openid: string;
  unionId: string;
  authCode: string;
  idToken: string;
  state: string;
}

/** 拉起华为账号登录页；用户登录后返回 openid/unionId/authorizationCode/idToken。 */
export async function loginWithHuaweiID(context: common.Context, state: string): Promise<HuaweiAccountInfo> {
  const provider = new authentication.HuaweiIDProvider();
  const req = provider.createLoginWithHuaweiIDRequest();
  req.forceLogin = false;
  req.state = state;
  const controller = new authentication.AuthenticationController(context);
  const resp = await controller.executeRequest(req);
  const lr = resp as authentication.LoginWithHuaweiIDResponse;
  const cred = lr.data as authentication.LoginWithHuaweiIDCredential;
  if (cred === undefined || cred.openID === undefined || cred.openID.length === 0) {
    throw new Error('HUAWEI_LOGIN_FAILED');
  }
  return {
    openid: cred.openID,
    unionId: cred.unionID,
    authCode: cred.authorizationCode === undefined ? '' : cred.authorizationCode,
    idToken: cred.idToken === undefined ? '' : cred.idToken,
    state: state,
  };
}
