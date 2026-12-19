# HarmonyOS 安全能力清点（对本项目的可用性，2026-12-19）

> 只列能直接用上的系统能力，按「立即采用 / 可选 / 不采用」分类。资料来自华为开发者文档与公开博客，具体 API 名与参数以目标 SDK（API 20+，HarmonyOS 6.0）实际为准。

## A. 立即采用

| 能力 | Kit / 模块 | 关键接口 | 用在哪 |
|---|---|---|---|
| 窗口隐私模式（防截屏/录屏） | `@ohos.window`（`ohos.permission.PRIVACY_WINDOW`） | `Window.setWindowPrivacyMode(true/false)`（Promise） | 所有显示码/密钥/恢复码/二维码/口令的页面；离开页面恢复 |
| 防窥保护（前摄感知他人注视） | `@kit.DeviceSecurityKit` → `dlpAntiPeep` | `isDlpAntiPeepSwitchOn()`、`getDlpAntiPeepInfo()`、`on/off('dlpAntiPeep', cb)` | 敏感页在窥视时蒙层隐藏（需系统开关 + 支持机型；不支持则不显示 chip） |
| 用户身份认证 | `@kit.UserAuthenticationKit` → `userAuth` | `getUserAuthInstance`、`AuthParam{challenge, authType, authTrustLevel}`、`getAvailableStatus`、`getEnrolledState`、`on('result')` | 启动门控；导出二维码前强制 PIN（UserAuthType.PIN） |
| 密钥管理（TEE） | `@kit.UniversalKeystoreKit` → `huks` | `generateKeyItem`、`initSession/updateSession/finishSession`；HUKS_TAG_AUTH_TOKEN、HUKS_TAG_USER_AUTH_TYPE、HUKS_TAG_KEY_AUTH_ACCESS_TYPE、HUKS_TAG_AUTH_TIMEOUT | `vault_key`（AES-256-GCM，用户认证访问控制）包裹 DEK；authToken 仅作放行凭据 |
| 加密/KDF/随机 | `@kit.CryptoArchitectureKit` → `cryptoFramework` | `createSymmetricKey`、`createCipher(AES-GCM)`、`createKdf(PBKDF2)`、`createRandom` | 容器与 L2 的 AES-256-GCM、PBKDF2-HMAC-SHA256、随机 nonce/salt |
| 关系型/偏好存储 | `@kit.ArkData`（relationalStore / preferences） | `getRdbStore`、`preferences` | `totp_items` 加密记录（不要用 Preferences 存密钥材料，见 B-1） |
| 扫码 | `@kit.ScanKit` | `scanBarcode` / `startScanForResult` | 添加 otpauth 二维码、扫描 Google 迁移码 |
| 华为账号授权 | `@kit.AccountKit` | 华为账号登录授权、获取用户级凭证 | 云端备份（L1） |
| 云开发 | `@kit.CloudFoundationKit` | cloudStorage / cloudFunction / cloudDatabase（用账号凭据换 access_token） | 单实体云备份、按账号托管 DEK |
| 剪贴板过期 | `@ohos.pasteboard` | 敏感内容系统 2 分钟自动过期；`clearData()` 可主动清空 | 复制 TOTP 码的 30 秒自清（再做一次主动清理） |

## B. 可选 / 视需求采用

| 能力 | Kit / 模块 | 关键接口 | 说明 |
|---|---|---|---|
| 关键资产存储服务（ASSET） | `@kit.AssetStoreKit` → `asset` | `asset.add/query/update/remove`；访问控制：属主、群组、锁屏状态、锁屏密码设置状态、用户认证；认证有效期最长 10 分钟 | 适合存**短敏感数据**（被包裹的 DEK、恢复码校验值、小令牌）。可把设计文档里 Preferences 里的 `vault_dek_wrapped` / `l2_dek_wrapped` 这类小密钥材料挪到 ASSET（按用户认证/锁屏状态加访问控制），比 Preferences 更稳。不是用来存 TOTP 条目的 |
| 超级隐私模式 | `@kit.DeviceSecurityKit` → `superPrivacyMode` | 查询/订阅超级隐私模式状态与管控策略 | 一键关闭位置/相机/麦克风。用来在扫码页提示「相机被超级隐私模式关闭」；也可订阅状态变化 |
| 系统完整性检测 / 安全检测 | `@kit.DeviceSecurityKit` → `safetyDetect` | `checkSysIntegrity`（JWS，需 nonce）、恶意 URL 检测、统一风控凭证 | 可选：云端备份接口在服务端校验系统完整性 JWS；离线 TOTP 不需要。引入网络依赖 |
| 密钥证明 | HUKS（Universal Keystore Kit） | `getKeyItemProperties`/密钥证明：X.509 证书链（根 CA→设备 CA→设备→密钥） | 可选：云备份后端可校验「这把密钥确实在 TEE 里、属于本 App」；不校验也能工作 |
| 设备状态检测 | `@kit.DeviceSecurityKit` → `DeviceVerify` | `deviceCertificate.getDeviceToken` | 主要用于首次安装/营销状态检测，本项目基本用不上 |
| 数字盾服务 | `@kit.DeviceSecurityKit` → `trustedAuthentication` | `trustedAuthentication(challenge, authID, label)`、生物特征认证交易 | 适合交易签名/防篡改（服务器参与）；纯本地 TOTP 用不到 |

## C. 不采用（有原因）

| 能力 | 原因 |
|---|---|
| 系统云备份 `BackupExtensionAbility` | 系统会自动把应用数据打进云备份 → **违反「从不自动上传、云端只保留一份备份实体」**。不声明该 extension；或确保备份配置不包含 vault 数据 |
| `Clipboard shareOption.INAPP` | 该选项只允许本应用读剪贴板；TOTP 码要粘到浏览器/其他 App，用了就没法用。只保留系统 2 分钟过期 + 主动清理 |
| FIDO2 / Passkey（在线认证 Kit） | 设计文档明确非目标 |
| DLP 数据防泄漏 Kit（企业水印/文件权限） | 企业级文件权限，不适用个人验证器 |

## 备注

- `ohos.permission.PRIVACY_WINDOW` 需要在 `module.json5` 的 `requestPermissions` 中声明（`ohos.permission.PRIVACY_WINDOW`）；不申请会报 201。
- `dlpAntiPeep` 需要用户在系统设置里开启防窥保护且机型支持；App 不能代为开启。
- 入口：`@kit.DeviceSecurityKit` 同时导出 `dlpAntiPeep`、`superPrivacyMode`、`safetyDetect`、`deviceVerify`、`trustedAuthentication`（具体导出以 SDK 为准）。
