# 转移二维码 / 云备份 安全审查（2026-12-19）

> 范围：Google 兼容迁移二维码（导出 + 导入）、华为账号云备份、截图防护。
> 依据：`harmony-2fa-authenticator-design.md`（v0.1）、UI 稿 v0.8、HarmonyOS 窗口隐私模式接口文档。

## 1. 格式时效核对（2026-12-19 实测）

| 来源 | 结果 |
|---|---|
| GitHub API `qistoph/otp_export`（格式说明参考仓库） | created 2020-06-04；`pushed_at` **2024-01-16**（最后一次提交 `06402e73`，Merge PR #5）；`updated_at` 2026-10-01（元数据变动，非代码改动）；未归档，45 stars，12 forks，1 open issue |
| PyPI `otpa`（otpauth ↔ otpauth-migration 转换库） | 最新 0.0.3，发布 **2026-11-02**；说明该格式仍有活跃的第三方实现 |
| Google 官方帮助（Transfer accounts） | 仍在维护「Transfer accounts / Export accounts / Import accounts」流程（迁移码仍是 otpauth-migration） |

结论：该格式是**社区逆向的事实标准**（非 Google 官方承诺的 ABI），参考文档自 2024-01 后未变，生态仍活跃。
对策：实现后必须用**当前版 Google Authenticator 真机实测**导出→导入双向；解析器对未知字段/未知枚举 fail-closed；在版本说明中标注「非官方格式，随 Google 版本变动可能失效」。

## 2. 迁移二维码的固有风险

`otpauth-migration://offline?data=...` 里的 secret 是**明文**（仅 protobuf + base64 + URL encode，无加密、无口令）。
所以凡能看到二维码的人/程序 = 拿到全部密钥。所有防线都在**屏幕上**和**时间窗**上。

## 3. 威胁 → 对策

| # | 威胁 | 对策（必须落地） |
|---|---|---|
| T1 | 系统截屏 / 录屏把二维码带走 | 显示页调用 `Window.setWindowPrivacyMode(true)`（系统隐私模式，窗口内容无法被截屏/录屏）；**await 成功后才渲染二维码**，失败则不显示二维码 |
| T2 | 恶意 App 用截屏/录屏通路抓取 | 同 T1（系统级取图路径拿不到窗口内容，多任务卡片显示隐私蒙层） |
| T3 | 应用切后台 / 最近任务缩略图 | 离开页面（onPageHide）立即清空二维码并关闭页面；回前台需重新认证再生成 |
| T4 | 旁人肩窥（屏幕前有他人在看） | 接入鸿蒙系统级**防窥保护 `dlpAntiPeep`**（前置摄像头感知，设备/系统开关支持时生效）：检测到窥视 → 立即用蒙层遮住二维码（26_AntiPeep_Mask）；不支持时不做 App 自研防窥、不加倒计时限制。显示前仍强制系统 PIN 认证 |
| T5 | 手机被他人拿到顺手导出 | 显示二维码前强制 **系统 PIN** 认证（UserAuthType.PIN，不走人脸/指纹） |
| T6 | 密钥进入日志 / 剪贴板 / 缓存 / 图片文件 | 二维码只在内存中构造与渲染；不写日志、不进剪贴板、不落盘、不生成图片文件 |
| T7 | 恶意/畸形二维码喂给导入 | 限制解析长度；严格 protobuf 解析；只接受 TOTP；校验 Base32 与字段范围；7 位 / 非 30 秒周期提示不支持；导入前必须预览确认；解析失败不崩溃、不改数据 |
| T8 | 旧二维码被重放 | 二维码不持久化、离开页面即失效；迁移 payload 本身无 nonce（静态密钥），故不在界面落盘、不提供保存 |
| T9 | 传输被中间人 | 无网络传输（屏幕→摄像头），此路径不涉及 |

> 设计修正（2026-12-19）：**不做 30 秒自动关闭倒计时**。Google / Microsoft 验证器都不做时间限制（用户层原因：扫码过程中可能被系统弹窗/来电打断）。二维码只在离开页面/切后台/锁屏时清除，由用户手动关闭。

## 4. HarmonyOS 侧实现要点

### 4.1 防截屏（窗口隐私模式）

| 项 | 内容 |
|---|---|
| 接口 | `window.Window.setWindowPrivacyMode(isPrivacyMode: boolean): Promise<void>`（callback / Promise 两个重载），API 9+ 可用 |
| 权限 | `module.json5` 的 `requestPermissions` 递增 `ohos.permission.PRIVACY_WINDOW`（系统授权，用户无需弹窗） |
| 作用域 | 整个窗口（不是单个页面/组件）：窗口内容在系统截屏、录屏中不可见；退后台时多任务卡片显示白色/隐私蒙层 |
| 开启时机 | 进入转移二维码页 → `setWindowPrivacyMode(true)` → **await 成功** → 生成并渲染二维码；失败则不显示二维码并给出错误 |
| 关闭时机 | 离开该页面（onPageHide）→ `setWindowPrivacyMode(false)`；其他页面（VaultPage、ItemDetail、RecoveryCode 等显示码页面）同样按页开关 |
| 时序坑 | 多页面并发异步开关会互相覆盖（onHidden 的异步 `false` 晚于 onShown 的 `true` 返回）→ 统一用一个「隐私模式控制器」（引用计数 / 串行队列），不要在页面里各自 Promise 链式调用；窗口实例用同步获取（如 `windowStage.getMainWindowSync()`）避免异步窗口实例竞争 |
| 边界 | 隐私模式不防外部相机拍摄屏幕；不能跨窗口（若二维码用单独窗口展示，需对那个窗口设置） |

参考：华为开发者文档 `@ohos.window (Window)` 接口说明（setWindowPrivacyMode 章节）；开发者社区多篇时序问题记录（异步窗口实例覆盖问题）。

### 4.2 防窥保护（`@kit.DeviceSecurityKit` → `dlpAntiPeep`）

| 项 | 内容 |
|---|---|
| 能力 | 系统利用前置摄像头感知屏幕前是否有非机主在注视；检测到窥视时通知应用隐藏敏感信息或拉起系统级蒙层 |
| 前提 | 用户在系统设置中开启「防窥保护」且设备支持（仅部分机型/系统版本有前摄感知能力）；App 不能自行开启 |
| 关键接口 | `dlpAntiPeep.isDlpAntiPeepSwitchOn()` 查询开关；`dlpAntiPeep.getDlpAntiPeepInfo()` 取当前/最近窥视状态；`dlpAntiPeep.on('dlpAntiPeep', cb)` 订阅状态变化；`dlpAntiPeep.off('dlpAntiPeep')` 释放 |
| 初始化顺序 | 先同步/异步取一次 `getDlpAntiPeepInfo()` 得到初始状态，再 `on()` 订阅（否则进入页面时已处于窥视态会漏掉） |
| 覆盖页面 | 转移二维码（16）、显示码列表（06）、详情大码（04）、恢复码（10）、隐私口令输入/设置（09、21）等敏感内容页；**例外**：恢复码展示页允许截屏（不启用窗口隐私模式），须为独立整页、只含恢复码与说明，不含账号/发行方/口令等其它敏感信息（D29） |
| 窥视时 | 立即覆盖敏感内容（蒙层文案「检测到有人注视屏幕 / 二维码已隐藏」，见 26_AntiPeep_Mask）；窥视解除后恢复显示；不把窥视当认证失败，不弹「认证失败」 |
| 不支持/未开启 | 正常展示页面（不做 App 自研防窥、不加倒计时限制）；界面不承诺「防窥已开启」（16 的 chip 仅在实际开启时显示） |
| 生命周期 | 页面 onPageShow 订阅、onPageHide 取消订阅并清理回调；避免重复订阅/泄漏 |

参考：华为开发者文档 [DlpAntiPeep（防窥保护）](https://developer.huawei.com/consumer/cn/doc/doccenter-references/api/devicesecurity-dlpantipeep-api)、[防窥保护最佳实践](https://developer.huawei.com/consumer/cn/doc/doccenter-advanced-features/bpta-antipeep-protection)。

### 4.3 剪贴板（TOTP 码复制）

- 官方 `@ohos.pasteboard` 文档里 `PasteDataProperty` 只有 additions / mimeTypes / tag / timestamp / localOnly / shareOption；**未见「敏感内容 2 分钟自动清除」的公开字段或开关**（论坛有「API 12 起敏感内容 2 分钟后自动过期」的说法，未在官方接口文档中找到对应属性，**不作为设计依赖**）。
- 系统组件提供主动清理接口：`SystemPasteboard.clearData()`（API 9+）、`clearDataSync()`（API 11+）。**据此做 30 秒主动清**：复制码后 30 秒调用系统剪贴板的 `clearDataSync()` 清空（不是自己另存一份再删，而是直接清系统剪贴板）。若剪贴板内容已被用户换掉，清空会影响别人内容 → 实现时先校验剪贴板内容/来源（`getDataSource()`、`timestamp`）仍属于本次写入再清；取不到就只记录不贸然清（实现阶段确认读取权限行为）。
- 不使用 `ShareOption.INAPP`（TOTP 码要粘到浏览器/其他 App）。
- 不写日志；不把码值放入任何持久化状态。

### 4.4 超级隐私模式（`superPrivacyMode`）

- 来源：`@kit.DeviceSecurityKit` → `superPrivacyMode`；系统一键关闭位置/相机/麦克风；需设备存在该选项（设置 > 隐私和安全 > 超级隐私模式）。
- App 行为：查询并订阅状态；**开启时在需要相机的页面**（添加扫码、转移账户扫码导入）显示提示条「超级隐私模式已开启：相机不可用，扫码功能暂不可用。请到系统设置中关闭后重试」（见 27_SuperPrivacyNotice），并禁用扫码按钮；手动输入密钥不受影响。
- 不主动要求关闭、不引导去改系统设置（只提示路径）。

### 4.5 HUKS 密钥证明（云端备份后端校验）

- 上传备份时，客户端把 HUKS 生成的**密钥证明证书链**（根 CA → 设备 CA → 设备证书 → 密钥证书）连同一次性 challenge 一并提交。
- 服务端必须校验：证书链到华为根 CA 的合法性；challenge 与本次请求一致（防重放）；证书里的应用 ID = 本应用；密钥用途/部件为 HUKS；证书未过期/未吊销。
- 校验失败 → 拒绝接受上传（以及拒绝下发 DEK/备份）；客户端提示失败原因类别（不泄露内部细节）。
- 注意：证书链校验必须在服务端做（根 CA 校验），客户端自校验无意义。

## 5. 云备份规则（按产品决定）

1. 云端只允许**一份备份实体**。
2. **从不自动上传**；用户登录华为账号后必须手动点击「上传备份」。
3. 上传前检测云端是否已有备份 → 有则弹「服务器上已存在备份」警告 + 确认覆盖（覆盖后旧备份不可找回）。
4. **仅当本机没有任何条目**且已登录时，才自动下载云端备份（进去时的恢复提示 14_AutoRestore_Toast）。
5. 本机已有条目 → 不自动下载；云端备份只可手动覆盖上传。
6. 退出登录 → 清除本地 DEK（沿用原设计），云端备份保留。
7. V1 **不提供本地导出/导入文件**（砍掉原 §7.2 / ExportImportPage 的 L1 本地导出口径）——迁移只走二维码。
8. **系统云备份只打包导出留痕**：`BackupExtensionAbility` 仅包含导出留痕目录（append-only log）；vault 数据库、密钥材料、二维码、口令不进入系统云备份。软件说明明示：「系统云备份只同步导出留痕，不含验证码与密钥。」（决策 D19/C12）
9. 对照参考：Google Authenticator（Android）允许 Android Auto Backup 备份**非密钥的偏好字段**，但 TOTP 数据不走 AAB（不进入系统自动备份），TOTP 只走它自己的 Google 账号同步 / Transfer accounts 二维码；我们与它类似——系统云备份只带走非敏感的导出留痕。

## 6. 展示页验收清单（实现阶段逐条验证）

- [ ] 触发导出前弹系统认证，且仅 PIN（UserAuthType.PIN）可过
- [ ] 隐私模式下 `setWindowPrivacyMode(true)` 成功后才渲染二维码；模拟失败路径：不渲染、报错
- [ ] 系统截屏/录屏尝试后，截得内容不含二维码（隐私蒙层/黑屏）
- [ ] 切后台 / 锁屏 / 离开页面 → 二维码立即清除、页面关闭（无 30 秒定时器）
- [ ] 无复制按钮、无保存/分享按钮、二维码不写日志/剪贴板/缓存
- [ ] 不设倒计时自动关闭（与主流验证器一致）；离开页面/切后台/锁屏 → 立即清除
- [ ] 防窥保护：设备支持且系统开关开启时，窥视状态 → 蒙层遮住敏感内容（含首帧初始状态）；不支持时正常显示
- [ ] 多批次时显示「第 1/N 个二维码」；一次只显示一个
- [ ] 含 7 位码 / 非 30 秒周期的条目在生成前提示不能进入迁移码
- [ ] 导入：解析前长度上限、严格字段校验、导入前预览、失败不崩溃不改数据
- [ ] 无文件导出入口（V1）
- [ ] 云备份：不自动上传；已有备份必须确认覆盖；空库登录才自动下载
- [ ] 导出留痕：每次生成转移二维码记一条；应用内无删除入口；系统云备份只包含留痕目录
- [ ] 显示一次性密码开关不持久化；L2 会话随锁屏/退后台失效；免重复认证默认关闭

## 7. 系统设置里「清除应用数据 / 卸载」能否被应用阻止（2026-12-19 查证）

- **普通应用做不到**：HarmonyOS 没有对第三方普通应用开放「禁止用户清除数据 / 禁止卸载」的接口；清除数据、卸载是用户在系统设置里的权利。
- **企业 MDM 才有**：MDM Kit 提供 `addDisallowedUninstallBundlesSync`（禁止卸载，需 `ohos.permission.ENTERPRISE_SET_BUNDLE_INSTALL_POLICY`，且调用方必须是 MDM 应用）；OpenHarmony 另有一个应用特权 `AllowAppDataNotCleared`（是否允许应用数据被删除），属于系统/厂商预置特权，不是普通 AppGallery 应用可申请的。
- **系统「应用锁」**：用户可以把「设置」加锁，间接增加清除数据的门槛，但需用户自己开启，App 无法默认开启。
- **产品应对**：接受“用户可清空/卸载”的现实，靠云备份做恢复。现有规则已覆盖：清空后被清掉的是本地 token 与数据 → 重新登录华为账号 → 本机为空 → 触发自动下载恢复（L1 直接恢复；L2 需口令/恢复码）。卸载重装同理。
- 结论：不在 V1 里为“防清除数据”做额外设计，也不申请 MDM 资质。
