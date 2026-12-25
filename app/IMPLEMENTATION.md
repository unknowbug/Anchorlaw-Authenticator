# AA验证器 · 实现状态与验证清单（v0.1）

> 对应规范：ui-design-v0.3 / backup-protocol-v0.2 / migration-format-v0.2 / acceptance-criteria-v0.1
> 构建：`scripts/build-app.sh`（hvigorw + 自带 SDK，compatible/target = 6.0.0(20)，实际 compileSdk 跟随 26）
> 产物：`app/entry/build/default/outputs/default/entry-default-unsigned.hap`

## 已实现

| 域 | 内容 | 代码 |
|---|---|---|
| TOTP 核心 | Base32 编解码、HOTP 动态截断、TOTP（SHA1/256/512、6/8 位、15–120s）、剩余秒/比例 | `core/totp.ts` |
| 迁移码 | Google migration protobuf 编解码/分批（10/码）、`otpauth://` 解析/格式化、分层校验与跳过计数、UTF-8/Base64 | `core/migration.ts` |
| 备份格式 | payload/container 校验、AAD 域分离、L2 块结构 | `core/backup.ts` |
| 口令策略 | NFKC、10–128、弱口令表、全同/连续检测、恢复码归一化 | `core/password.ts` |
| 平台密码 | HMAC、AES-256-GCM、PBKDF2、HKDF、随机数（Crypto Architecture Kit） | `core/crypto-harmony.ets` |
| 密钥管理 | HUKS `aa_vault_key` 包裹 `local_dek`（AES-GCM，AAD 绑定）；seal/open；clearAll | `service/key-manager.ets` |
| 加密存储 | 条目/设置 JSON 经 `local_dek` AES-GCM 加密存 Preferences；vault_id/device_id | `service/vault-store.ets` |
| L2 服务 | enable（PBKDF2 KEK / wrapped L2_DEK / verifier / 恢复码）、unlock、recovery unlock、change passphrase、disable | `service/l2-service.ets` |
| 备份服务 | buildPayload、sealL1/openL1、sealL2/openL2（HKDF per-upload subkey） | `service/backup-service.ets` |
| 云传输（开发模拟） | `CloudTransport` 抽象 + `StubCloudTransport`（Preferences 模拟单实体、版本号、冲突 409）；`BackupController` 上传/恢复/删除 | `service/cloud-transport.ets`、`service/backup-controller.ets` |
| 门控 | UserAuthenticationKit：PIN 恒加、指纹（enrolled）、人脸（enrolled 且 ATL4 可用）；失败/取消停留；不自动重试 | `pages/Index.ets` |
| 系统安全 | setWindowPrivacyMode（解锁后开、锁定时关）；dlpAntiPeep 订阅（蒙层）；superPrivacyMode 监听；剪贴板 30 秒比对后 clearDataSync | `service/system-security.ets`、`pages/Index.ets` |
| 生命周期 | onBackground→AppStorage lockSignal；宽限期（0/15/30/60）计时；onForeground 取消 | `EntryAbility.ets`、`Index.ets` |
| UI | Gate、Vault（列表/显示码开关/搜索/排序模式）、详情、条目设置（删除确认）、手动添加、扫码导入（Scan Kit）、设置、L2、转移二维码（QRCode）、备份（开发模拟）、清空本机（仅二次确认） | `pages/Index.ets` |

## 未完成 / 过渡实现（交付前必须处理或明确接受）

| # | 项 | 现状 |
|---|---|---|
| 1 | 云备份真实通道 | 目前是 `StubCloudTransport`（本地模拟）+ 本地 dev L1 key；**未接 Account Kit / CloudFoundationKit/后端 API / 单实体 CAS `If-Match`** |
| 2 | 密钥证明 | 未实现 HUKS `attestKeyItem` + 服务端校验；上传/下载未带证明 |
| 3 | 存储引擎 | 条目存 Preferences 加密 JSON，非规范的 RelationalStore 表 `totp_items` |
| 4 | HUKS 用户认证访问控制 | `aa_vault_key` 目前无 `HUKS_TAG_USER_AUTH_TYPE` / `AUTH_TOKEN` 访问控制，authToken 未用于解密 |
| 5 | 冷启动自动拉云备份 | 已按开发模拟云实现：解锁后空库+云端有备份 → 自动恢复（L2 需先解锁）；本机+云端都有数据 → 数据对照（保持本机 / 用云端覆盖 + 系统认证）；仍基于 StubCloudTransport |
| 6 | 账号绑定 openid | 未接 Account Kit，`openid` 为开发占位 `dev-<vaultId>`；换账号上传确认未实现 |
| 7 | 单条 otpauth:// 展示页 | 已做（详情页「单条二维码」→ otpQr 页，离开/锁定清空） |
| 8 | 相册选图识别 | 已做：PhotoViewPicker + detectBarcode.decode |
| 9 | 系统云备份留痕 | BackupExtensionAbility 未建；导出留痕未落盘（仅设计） |
| 10 | 迁移码导入预览页（17） | AlertDialog 确认 + 跳过计数 + 批次去重（内存）；非独立 17 页面 |
| 11 | L2 页面细节 | 已做启用/解锁/恢复码解锁/修改口令/关闭 L2 + 失败退避（30s 起翻倍到 300s）；「修改后立即上传覆盖」引导未接 |
| 12 | 安全细节 | 恢复码页未单独整页（用页面内文本）；未实现「恢复码页可截屏例外」的页面级开关（当前全 App 解锁后统一开隐私模式） |
| 13 | 锁定规则 | 退后台锁定信号不覆盖进程被杀；应用重启后 locked=true 已满足；剪贴板 30 秒计时器在进程被杀时丢失 |
| 14 | 测试 | 设备端无自动化测试（ohosTest/hypium 未接）；核心纯逻辑 150 项 Node 测试通过；HUKS/crypto/系统安全/扫码/QRCode 需在 Mate 60 真机验证 |
| 15 | 图标/启动页/签名 | 占位图标；unsigned HAP，需要签名配置才能装机 |

## 真机验证清单（Mate 60 · HarmonyOS 7.0，API target 20）
- 冷启动 Gate → 认证成功 → Vault；取消/失败停留。
- 添加（手动 Base32 / 扫码 otpauth / 扫码 migration 批量）、移除、搜索、排序保存后重进。
- 显示码、复制、倒计时、粘贴到其他 App。
- HUKS 流程：首次生成 local_dek；二次启动解密读取条目（若 HUKS GCM 参数不对会在此暴露）。
- L2：启用→恢复码→上传→删除本机数据→恢复(L2需口令)；错口令；恢复码解锁；修改口令；关闭 L2。
- 安全：截屏/录屏受限；防窥 HIDE 蒙层；超级隐私模式提示；退后台锁定与宽限期。
- 迁移：生成 QR → Google Authenticator 扫码导入 → 核对 6 位码；反向 Google 导出 → 本 App 扫码导入。

## 交付阶段更新（Round 20 之后）

已补齐（相对上文「未完成」表的变化）：
- 门控：认证成功前不加载条目；Gate 自动拉起一次认证 + 「重新检测认证方式」。
- 云端破坏性操作（覆盖上传/覆盖本机/删除云端）确认后走系统身份验证；转移二维码生成前 PIN-only 验证 + 审计留痕。
- 宽限期基于 `pendingLockAt`（回前台未过期取消待锁）。
- L2：`unlockFromBlock/adoptBlock`（新设备用云端容器 l2 块解锁恢复）、启用确认框、关闭前真正校验当前口令、失败退避、修改口令提示覆盖。
- 迁移：singular 字段首值生效、未预期 query 参数拒绝、超长条目跳过计数、批次去重（内存）。
- 单条 otpauth:// 二维码页、相册选图 detectBarcode、关于与隐私政策页、防窥 chip、全局崩溃日志（filesDir/crash.log）。
- 隐私模式失败 fail-closed；恢复码展示临时允许截屏（await 成功才恢复）。

仍阻塞交付（环境依赖）：
1. 真实 Account Kit / CloudFoundationKit 后端与 KMS 托管 `backup_dek_L1`（当前 StubCloudTransport + dev L1 key，仅开发模拟）。
2. HUKS 用户认证访问控制（HUKS_TAG_USER_AUTH_TYPE / AUTH_TOKEN）与 HUKS 密钥证明 + 服务端校验未实现。
3. 存储仍为 Preferences 加密 JSON（非 RelationalStore 表）。
4. 真机验证：`hdc list targets` 为空；Emulator 镜像未下载；无签名配置（unsigned HAP 不能安装）。
5. 页面级隐私矩阵/防窥精细控制、部分低优先 UI 细节、弱口令黑名单扩充、设备端自动化测试未完成。

## 真机验证记录（Mate 60 · HarmonyOS 7.0.0.130 · API 26 · 2026-12-19）

签名：AGC 调试证书 `aa-debug` + 调试 Profile（设备 UDID 已登记），`hap-sign-tool sign-app` 逐次签名；`hdc install -r` 安装成功；WLAN hdc `tconn 192.168.3.26:45195` 连接。

| 项 | 结果 |
|---|---|
| 门控权限 | 缺 `ohos.permission.ACCESS_BIOMETRIC` 时 `getAvailableStatus` 报 Permission denied → 已加到 module.json5；认证弹窗正常（人脸优先，回退指纹/密码） |
| HUKS | `isKeyItemExist` 在无密钥时 reject 12000011（不是返回 false）→ 已 catch；`generateKeyItem ok` / `huks wrap ok len=48` / 二次启动 `isKeyItemExist=true` 并读回条目 |
| TOTP | JBSWY3DPEHPK3PXP 显示码与 Node 独立计算一致（998256 / 708588 两次）；显示码开关、倒计时环（自绘 Clockwise 空白扩大） |
| 锁定 | Home 回后台 → 回前台自动锁定并自动拉起认证（人脸在镜头前自动通过）；宽限期按时间戳计算 |
| 隐私模式 | 解锁后系统 `snapshot_display` 为纯黑（隐私模式生效）；恢复码页临时关闭（截屏例外）并在确认后 await 恢复 |
| 防窥/超级隐私 | 设备系统开关关闭时日志 `antiPeep=off superPrivacy=off`（能力探测正常） |
| L2 | 启用（PBKDF2 600k、恢复码 B276 9E30 67B9 A170 A2DF 3E7F 46F6 2736）→ 重启后需重新输口令 → 正确口令解锁、错误口令计数退避（field 正确清空，第 5 次起 30s → 60s…上限 300s）→ 修改/关闭（关闭需再输当前口令） |
| 云备份（stub） | L2 上传 v1；数据对照「用云端覆盖」→ 系统认证 → 恢复；关闭 L2 后覆盖上传 → `L1 · 1 个条目 · v2`；删除条目 → 从云端恢复 → 条目回来；清空本机 → 云端仍在（openid 改为独立偏好稳定值）→ 恢复成功 |
| 迁移 | 转移账户前系统 PIN 弹窗 → 通过后显示 QRCode（1/1 个二维码 · 共 1 个条目）、禁止截屏 chip；`audit_log` 写入加密偏好 |
| 剪贴板 | 点验证码复制 → `copied len=6` → 30s 定时 → `hadData=yes` → `cleared`（READ_PASTEBOARD 受限无法读回比对，best-effort 清空） |
| UI 对齐 | 01/02/04/05/07/08/09/12/16/20/28/44 画板：Gate 圆底蓝色锁图标、Vault 头像卡/图标顶栏/＋菜单/图标 Tab、详情大环+大码+点击复制、条目设置、手动添加（分段控件/高级/提示/胶囊按钮）、设置分组卡、L2 三步、备份页分组卡、转移页 chips+白卡 QR+关闭胶囊；弹窗自绘左对齐 |

尚未真机验证 / 仍缺：
- 真实 Account Kit / CloudFoundationKit / 后端 API / KMS 托管 backup_dek_L1 / HUKS 密钥证明（当前 StubCloudTransport）
- 防窥 HIDE 蒙层与超级隐私模式（需系统设置里开启两项功能）
- 相机扫码、相册选图识别、Google Authenticator 互扫迁移（需要第二台设备/浏览器生成 otpauth 二维码）
- HUKS 用户认证访问控制（AUTH_TOKEN）、RelationalStore、设备端自动化测试

## 最终状态（Round 35）

- 构建：`app/` ArkTS Stage 工程，`hvigorw clean` 后 `assembleHap` 成功；产物 `app/entry/build/default/outputs/default/entry-default-unsigned.hap`，经 `hap-sign-tool sign-app`（调试证书 `aa-debug` + 调试 Profile）签出 `entry-default-signed.hap`，`hdc install -r` 安装到 Mate 60。
- 签名/安装命令：见 `.artifacts/` 与上文；证书/Profile 在 `~/.aa-signing/`（`aa.p12`、`aa-debug.cer`、`AA验证器Debug.p7b`）。
- 测试：`bash tools/run-core-tests.sh` → 154 通过（TOTP 47 / Migration 80 / Backup 17 / Password 10）。
- 独立审查：`.investigations/impl-review-001/002/003.md`，三轮均无未解 blocking（003 的 B-1/B-2 已修：云端 L2 解锁改用容器 vault_id；ackRecovery fail-closed；另修 S-14/15/20/22/23/25/26/27/31/32/33）。
- 本轮之后新增：云端操作身份验证仅 PIN（D46/AC-15 更新）；导出留痕独立 HUKS 密钥 + `aa_audit` 偏好（清空本机不删）；读失败 fail-closed 锁定；L2 关闭重置退避计数；迁移生成跳过超长条目并计数。

已知限制（如实保留）：
1. 云通道为 `StubCloudTransport` + 本地 dev L1 key 的开发模拟；真实 Account Kit / CloudFoundationKit / 后端 API / KMS 托管 `backup_dek_L1` / HUKS 密钥证明未接（协议 §API 契约见 `backup-protocol-v0.2.md`）。
2. 本地存储仍是 Preferences 加密 JSON，未迁 RelationalStore；`aa_vault_key` 未绑定 HUKS 用户认证访问控制（认证门在应用层：认证成功前不加载数据，锁定清内存）。
3. 真机未验证项：防窥 HIDE 蒙层/超级隐私（系统开关关闭）、相机扫码与相册识别、与 Google Authenticator 互扫迁移（需第二台设备）。
4. 无设备端自动化测试（ohosTest/hypium 未接）。

## Round 36：HTTP 云端适配层（可配置）

- 新增 `service/cloud-http.ets`：`HttpCloudTransport implements CloudTransport`，按 `backup-protocol-v0.2 §5` 调 `/v1/backup/meta|backup`（GET/PUT/DELETE），带 `Authorization: Bearer`、`If-None-Match: *` / `If-Match: <version>`、`Idempotency-Key`；错误响应 `{code}` 透传为 Error('代码')。
- 选择逻辑：`aa_config` 偏好里 `api_base` 非空 → HTTP 适配层（`session_token` 同时从 `aa_config` 读）；为空 → `StubCloudTransport`。
- 尚未实现：Account Kit 授权码换会话（`/v1/session/exchange|refresh|logout`）、`/v1/attest/challenge` + HUKS 密钥证明请求头、真实服务的响应结构联调（无后端可测）。

## Round 37：HTTP 会话方法

- `HttpCloudTransport` 增加 `exchange(authCode, state, codeVerifier)`（POST `/v1/session/exchange`，保存 openid/session_token/refresh_token 到 `aa_config`）、`refresh()`（POST `/v1/session/refresh`）、`logout()`（POST `/v1/session/logout` 后清本地会话；local_dek 与条目保留）。
- 请求头：`session_token` 非空时带 `Authorization: Bearer`（exchange 不需要）。
- 仍未实现：Account Kit 登录组件调用（拿 authCode/state/codeVerifier 的真实入口）、`/v1/attest/challenge` 与 HUKS 密钥证明请求头。

## Round 38：attestation challenge 骨架

- `HttpCloudTransport`：对 `/v1/backup` 的 GET/PUT/DELETE 前先 POST `/v1/attest/challenge` `{operation: download|upload|delete, request_hash: SHA-256(body)}`（GET/DELETE 用空串哈希，cryptoFramework SHA-256），再调用 `AttestationProvider(challenge, method, path, bodyHashHex)` 拿请求头；provider 未设置 → 抛 `ATTESTATION_UNAVAILABLE`（fail-closed，不发备份请求）。
- `meta` 与 session 接口不带证明。HUKS 密钥证明的 provider 实现仍缺（本机无签名密钥与 attestKeyItem 调用）。


## 防窥保护结论（2026-12-20 实测）

- 系统 `DLP_HIDE` 日志：`GetMainSwitchStatus isOpen: true`、`Foreground sensitive app: com.anchorlaw.authenticator` —— 系统开关与授权生效（用户在系统设置里给 AA验证器授权了防窥保护）。
- App 调用 `dlpAntiPeep.isDlpAntiPeepSwitchOn/getDlpAntiPeepInfo/on` 时系统报 `CheckAntiPeepPermission: call without permission ohos.permission.DLP_GET_HIDE_STATUS` → 一直 `antiPeep=off`。
- 把 `DLP_GET_HIDE_STATUS` 写入 `module.json5` 后 `hdc install` 失败 `9568289 grant request permissions failed`：该权限是受限权限，普通应用需 ACL 审批。已撤回权限申请并恢复安装。
- 因此：**HIDE 遮罩交给系统级防窥（用户按应用授权）**；App 不申请该权限、不自绘蒙层（代码调用仍容错静默降级）。窗口隐私模式（禁截屏/录屏）仍由 `setWindowPrivacyMode` 正常生效（已验）。


## Round 39–40：纯系统云空间路线（D48）

- 删除：`service/cloud-http.ets`、`service/cloud-transport.ets`、`service/huawei-account.ets`；Index 中的 Account Kit 登录/退出/脱敏 openid、`doUpload/doRestore/doDeleteCloud/refreshBackupMeta/checkCloudOnUnlock/unlockCloudL2*`、`cloudAuthTypes/DEV_CLOUD_AUTH_ALL`、`cloudBusy`；AppSettings 的 `lastAccountOpenid/lastBackupAt/cloudCheckDone`；`VaultStore.getOrCreateDevOpenid/getApiBase`；`module.json5` 的 `client_id` metadata。
- 保留：系统云空间备份（`EntryBackupAbility` + `backup_config.json` includes `files/cloudbackup/`）、`BackupController`（仅 buildCloudSpaceContainer / unlockL2FromContainer / restoreFromContainer）、`cloud-space.ts` 文件读写、L2 隐私口令全功能（启用/解锁/恢复码/修改/关闭/退避，D46 的仅 PIN 规则随云端操作删除而失效）、迁移二维码、其他本机功能。
- 备份页只保留「系统云备份（华为云空间）」区：写入系统云备份 / 从系统云备份恢复；设置页移除「华为账号」行。


## Round 41：英文适配（i18n）

- 新增 `core/i18n.ts`：`initI18n()` 读取系统语言（`@kit.LocalizationKit` `i18n.System.getSystemLanguage()`），`t(zh, ...args)` 按语言返回中文或英文，支持 `{0}` 占位；
- 新增 `core/i18n-dict.ts`：190+ 条中→英对照（键为中文原文）；Index.ets 中全部中文字面量改为 `t(...)`，动态拼接改为模板占位；
- 资源目录 `resources/en_US/element/string.json` 与 `AppScope/resources/en_US/element/string.json`：英文应用名 `AA Authenticator`；
- `aboutToAppear` 中初始化 i18n；新增 `tools/tests/test-i18n.mjs`（字典与占位校验）。


## Round 45：应用更名 + 1.0.1（审核驳回“应用名称为广义归纳类词汇”）

- 应用中文名：AA验证器 → **锚点验证器**；英文名：AA Authenticator → **Anchorlaw Authenticator**（AppScope/entry 的 string.json、Gate 标题、关于页、i18n 字典、README/PRIVACY/listing 同步）
- 版本：versionName 1.0.0 → **1.0.1**，versionCode 1000000 → **1000001**（同一 versionCode 不可重复上传）
- 商店截图：16:9 与竖版门控图的画板旧名「AA验证器」重绘为「锚点验证器」，徽标同步（`design/build_store_16x9.py`）
- 包名 `com.anchorlaw.authenticator` 不变；发布签名与 `.app` 打包流程见 `tools/build-release-app.sh`
