---
id: impl-review-001
kind: review
status: draft
created: 2026-12-19
owner: lead
reviewer: judge-impl-001（隔离 Judge，anchor.judge）
target: app/ 实现（ArkTS Stage 工程）对照 ui-design-v0.3 / backup-protocol-v0.2 / migration-format-v0.2 / acceptance-criteria-v0.1
git_head: e97f122（审查期间由 6e912de 前进一个文档提交，代码文件未变）
---

# 实现审查意见 impl-review-001 —— 验收判据 AC-01..AC-30 逐条对照

> 审查角色：隔离 Judge。本文件只出意见：**不改任何代码、不改任何 status、不改 index.yaml**。
> 三源核对：`.artifacts` 快照（四份规范，均 `status: candidate`）、`git` 工作区（干净，HEAD `e97f122`）、实测验证（core 测试 + clean 构建）。

## 0. 核对基线与实测结果

| 项 | 实测 | 证据 |
|---|---|---|
| git 状态 | 工作区干净；HEAD `e97f122` = `6e912de` + 仅新增 `app/IMPLEMENTATION.md` | `git log --oneline -3`、`git status --short`（空） |
| core 测试 | `bash tools/run-core-tests.sh` 退出码 0；TOTP 47、Migration 76、Backup 17、Password 10，**合计 150 通过 / 0 失败** | `.tmp/core-tests-judge.log` |
| HAP 构建 | `hvigorw clean` 后重新 `assembleHap ... --no-daemon`：`CompileArkTS` 实际执行 2.6 s，`BUILD SUCCESSFUL`，退出码 0；产物 `entry-default-unsigned.hap`（440505 B，22:55 重新生成） | `.tmp/hvigor-judge-cleanbuild.log` |
| 构建告警 | `WARN: No signingConfig found for product default`（unsigned HAP，README 已注明） | 同上 |
| 实现自述 | `app/IMPLEMENTATION.md` 有"已实现"表 + "未完成/过渡实现"15 项 + 真机清单；"未完成"表如实披露了桩传输、无密钥证明、无 HUKS 用户认证访问控制、无 17 预览页、无留痕、无退避等 | `app/IMPLEMENTATION.md` |

**机械门禁判定**：测试通过、构建通过、`IMPLEMENTATION.md` 的"已实现"表经逐行核对与代码一致（无夸大的声称）→ **blocking：无。**

## 1. 结论摘要

- AC-01..AC-30：**已实现 12 条**（01/02/03/04/06/08/09/11/12/23/28/29）、**部分实现 7 条**（07/10/13/16/19/27/30）、**未实现或与规范不符 11 条**（05/14/15/17/18/20/21/22/24/25/26）。
- 核心纯逻辑（TOTP / 迁移编解码 / 备份格式与校验 / 口令策略 / L2 密码学参数）质量好，测试覆盖到位。
- 缺口集中在**平台接线与流程编排层**：HUKS 未绑定用户认证访问控制、云端破坏性操作无系统认证、转移二维码无 PIN 门槛、隐私模式未按页面矩阵 fail-closed、宽限期计时存在逻辑漏洞。
- **推荐状态：保持 draft**（理由见 §5）。无机械 blocking；有 6 项高优先 should-fix 建议在升 `candidate` 之前完成（S-01..S-06），其中 S-02/S-03/S-04 与验收判据直接矛盾。

## 2. 验收判据逐条对照（AC-01..AC-30）

| ID | 状态 | 证据（文件:行） | 说明 |
|---|---|---|---|
| AC-01 | 已实现（视图层） | `pages/Index.ets:1088-1089`（locked 时只构建 `gateView()`）；`33`（locked 默认 true） | 视图树无 issuer/account/secret/码值。附注：`boot()` 在锁定态即 `loadItems()` 并每秒算码（`93-117`），数据在内存但未渲染 → I-01 |
| AC-02 | 已实现 | `Index.ets:226-246`（230 行 `FACE` 需 `credentialCount>0` 且 `getAvailableStatus(FACE, ATL4)` 成功；244 行 `PIN` 恒入列）；`217-224`（`getAvailableStatus` 抛错即判不可用） | 符合 |
| AC-03 | 已实现 | `Index.ets:299-303`（取消/失败仅设 `gateError`，`locked` 保持 true，无自动重试）；`types.ts:24`（`graceSeconds: 0`）；`EntryAbility.ets:12-18`（前后台信号） | 默认 0 秒 → 退后台即锁。宽限期路径缺陷见 S-05 |
| AC-04 | 已实现 | `Index.ets:283-307`（`userAuth.getUserAuthInstance` + `WidgetParam{title}`，系统弹窗） | 无 App 自绘人脸/指纹/PIN 控件 |
| AC-05 | **与规范矛盾** | `service/key-manager.ets:36-47`（生成 `aa_vault_key` 只设 ALG/KEY_SIZE/PURPOSE/PADDING/GCM，**无 `HUKS_TAG_USER_AUTH_TYPE`/AUTH_ACCESS_TYPE/AUTH_TIMEOUT**）；`Index.ets:290-305`（`res.token` 未被取用，未传 HUKS） | 认证只是 UI 路由门；`local_dek` 的 HUKS 解包不要求用户认证，任意进程内代码路径（含 `boot()`）均可解出条目。IMPLEMENTATION.md #4 已披露 → S-01 |
| AC-06 | 已实现 | `core/totp.ts:81-105`；`tools/tests/test-totp.mjs:12-30`（RFC 6238 SHA1/256/512，6 位=8 位末 6 位） | 47 项通过，实测 |
| AC-07 | **部分** | `Index.ets:335`（手动添加固定 `SHA1 / 6 / 30`）；`Index.ets:709`（仅静态说明，无高级字段）；`Index.ets:540,644`（码原样渲染，无 6→3+3 / 8→4+4 分组）；`Index.ets:543,645`（倒计时仅文本，无 ≤5s warning 色、无环） | 核心层支持 6/8 且拒绝 7（`migration.ts:412`），但 UI 手动添加无 8 位/算法/周期入口；7 位提示未映射为中文（`Index.ets:423` 直接回显错误码）→ S-06 |
| AC-08 | 已实现 | `key-manager.ets:88-110`（HUKS 生成/包裹/解包 `local_dek`）；`vault-store.ets:46-51`（`local_dek` AES-256-GCM 存条目）；`Index.ets:93-98`（启动不依赖登录） | 离线初始化 ✓。HUKS 访问控制缺口同 S-01 |
| AC-09 | 已实现 | `Index.ets:37`（默认 false）、`499`（`lockNow` 复位）、`571-573`（开关）；`vault-store.ets:53-70`（settings 无 showCodes 字段） | 不持久化 ✓。开关位于 Vault 顶栏而规范 D2 是"+"菜单 → S-16 |
| AC-10 | **部分** | 无查重：`Index.ets:314-346, 427-442`；单条扫码直接添加：`415-418`；批量走确认：`409-414`（AlertDialog，仅显示条目数，**未展示 skipped 计数**，非 17 预览页）；`migration.ts:317-323` 已产出 skipped | 预览确认存在但内容不完整 → S-10 |
| AC-11 | 已实现 | 无编辑入口（`Index.ets:627-652` 详情只有复制/返回/⋯；`655-676` 条目设置只有删除）；删除路径 `637-638` → `663-671`（仅 AlertDialog）→ `348-359`；清空本机 `748-756`（仅 AlertDialog）→ `822-834`；无墓碑字段（`types.ts:5-14`） | 符合 D41/D42/D43 |
| AC-12 | 已实现 | `vault-store.ets:33-51`（本地只看 `local_dek`）；`l2-service.ets` 只被 `backup-controller.ets:63-88` 调用 | 看码不碰 L2 ✓ |
| AC-13 | **部分** | `cloud-transport.ets:26-83`（单实体、本地 Preferences 桩）；`Index.ets:905-918`（不自动上传；无备份直传，有备份先确认）；**空库自动下载未实现**（无 `items.length===0` 自动恢复路径） | 传输为开发模拟桩（IMPLEMENTATION.md #1）→ S-08/S-09 |
| AC-14 | **未实现** | 无 24 对照分支；`Index.ets:919-927`（覆盖本机只有 AlertDialog，无系统认证）；`backup-controller.ets:77-92`（恢复不合并，直接整库替换） | "不合并"符合；24/25 缺失 → S-09 |
| AC-15 | **未实现** | `Index.ets:905-936`：覆盖上传 / 覆盖本机 / 删除云端三个分支均只有 `AlertDialog`，**无 UserAuthenticationKit 二次认证**；`doDeleteCloud`（879-888）直接调用 | 与 D40 直接矛盾 → S-02 |
| AC-16 | **部分** | `backup-controller.ets:77-92`（L2 需内存已解锁 DEK，否则 `L2_LOCKED`；解密完成才 `saveItems`，失败不写本机）；`Index.ets:801-802`（错口令统一"口令错误"）；但 `backup-controller.ets:41-52` L1 密钥为**本机随机生成并存 Preferences**，新设备用新密钥 → 桩环境下跨设备 L1 恢复不成立 | 原子性 ✓；L1 密钥托管缺失 → S-08 |
| AC-17 | **未实现** | `cloud-transport.ets:63-71`（仅 `cur!==null && !overwrite` 抛 `BACKUP_EXISTS`；无 expected version / 无 `VERSION_MISMATCH`）；`backup-controller.ets:59-74`（不读 meta.version） | → S-08 |
| AC-18 | **未实现** | 全仓无 `attestKeyItem` / challenge / 签名 / 证书链代码（`grep` 无命中）；`cloud-transport.ets` 无证明字段 | IMPLEMENTATION.md #2 已披露 → S-08 |
| AC-19 | **部分** | `Index.ets:1040-1048`（确认，无系统认证）→ `967-979`（要求 `l2.isUnlocked()`，以会话已解锁代当前口令校验）；`l2-service.ets:192-197`（删除 `l2_state`，恢复码随之失效）；`backup-controller.ets:63-71`（`loadState()===null` 走后台上传 L1） | 口令校验为代理判定（改口令后仍处于解锁态可不再验口令直接关闭）→ S-15 |
| AC-20 | **未实现** | `Index.ets:771-795`（启用无"下次上传将覆盖/标记 L2"提示与立即上传引导）；`949-965`（修改口令无"旧云端备份仍由旧口令保护"提示） | → S-15 |
| AC-21 | **未实现** | 无登录/会话/退出代码（`grep 登录\|退出` 仅命中 L2 文案）；`Index.ets:836-838` `devOpenid()` 为 `'dev-'+vaultId` 占位 | IMPLEMENTATION.md #6 → S-09 |
| AC-22 | **未实现** | `module.json5:1-38` 无 BackupExtensionAbility；无导出留痕日志；`backup-service.ets:13-23` payload 无留痕字段（业务备份侧符合） | → S-03/S-09 |
| AC-23 | 已实现 | `Index.ets:1073`（核对提示原文）；`808-820`（生成前无预检、不弹窗、不剔除）；无 31 弹窗 | 超限条目未按 migration §1.1 跳过并计数 → S-14 |
| AC-24 | **与规范矛盾** | `Index.ets:744-745` → `808-820`（`buildTransfer` 直接生成，**无系统 PIN 认证**）；`1054-1083`（无 30 秒倒计时 ✓；无复制/保存 ✓）；`496-509` `lockNow()` **未清 `transferUris`**；锁屏/后台清码缺失；无留痕写入 | PIN 门槛与清码生命周期缺失 → S-03 |
| AC-25 | **与规范矛盾** | `Index.ets:469-474` `onUnlocked()` 全局 `setPrivacyMode(true)` 且**不检查返回值、不等待**就渲染；无页面级矩阵开关；`l2View` 恢复码分支（`999-1008`）仍处于隐私模式开启态（应为唯一例外） | fail-open + 矩阵缺失 → S-04 |
| AC-26 | **与规范矛盾** | `Index.ets:999-1008`（恢复码内嵌在 L2 页，非独立整页；无勾选禁用；按钮始终可点）；隐私模式开启 → 截屏受限，与 D29/AC-26 相反 | → S-04 |
| AC-27 | **部分** | `system-security.ets:28-48`（先 `isDlpAntiPeepSwitchOn`，再 `getDlpAntiPeepInfo()` 初始态，再 `on`）；`Index.ets:1109-1114`（蒙层）；但 `onUnlocked` 未 await → 首帧可能未命中；全仓无任何防窥 chip | → S-16 |
| AC-28 | 已实现 | `Index.ets:687-692`（`superPrivacyOn` 时扫码按钮禁用 + 提示文案）；`system-security.ets:63-87`（订阅 + 初始查询）；手动输入表单仍可用 | 无独立 27 页（就地提示）→ S-16 |
| AC-29 | 已实现 | `Index.ets:361-372`（`setData` → Toast → `setTimeout 30000`）；`374-384`（读主文本比对后 `clearDataSync()`） | 进程被杀丢计时（IMPLEMENTATION.md #13）→ I-05 |
| AC-30 | **部分** | `core/migration.ts:223-275, 277-338, 349-365, 383-429`（分层拒绝/跳过实现，`test-migration.mjs` 76 项通过）；无真机 11 项验证记录；`296-298` singular 取**末值**（规范取首个）；`354-362` 忽略 data 以外 query 参数；批次生命周期（10 batch_id/≤2000/重复码/锁屏清空）未实现（`Index.ets:401-425` 每次扫码即导入） | → S-14/S-10 |

## 3. 专项检查表（lead 指定项）

| 检查项 | 结论 | 证据 |
|---|---|---|
| 硬编码 / 明文存储 | ⚠ 条目与设置加密 ✓；**dev L1 备份密钥明文 base64 存 `aa_dev_backup`**；**"云端"实体实际存于本机 `aa_cloud_stub`**；`openid` 为 `'dev-'+vaultId` 占位；`HUKS` 别名 `aa_vault_key` 常量属正常 | `backup-controller.ets:40-52`；`cloud-transport.ets:35,69`；`Index.ets:836-838`；`key-manager.ets:8` |
| 密钥处理 | `local_dek` 32B 随机、仅内存缓存、HUKS 包裹 ✓；`L2_DEK` 仅内存 + wrapped 落盘 ✓；锁定时 `l2.lock()` 清 DEK ✓；L1 密钥问题见上；`clearAll` 删 HUKS key 与包裹 ✓ | `key-manager.ets:88-110,129-141`；`l2-service.ets:107-125,207-209`；`Index.ets:505` |
| HUKS 使用 | AES-256-GCM 包裹/解包、AAD 绑定 ✓；**无用户认证访问控制标签、authToken 未使用** ✗ | `key-manager.ets:36-47`；`Index.ets:290-305` |
| 门控（PIN 保底 / 人脸仅 ATL4） | ✓ PIN 恒入列、FACE 需 enrolled + ATL4、指纹 enrolled 即可、取消/失败不自动重试；Gate 未自动 start 一次、无"重新检测认证方式"按钮（规范 §5.1 文字项） | `Index.ets:226-246, 248-312, 511-526` |
| L2 流程 | 参数正确：PBKDF2-SHA256 600000、16B salt、verifier `H2FA-VERIFY`、AAD 域分离、恢复码 32 hex、口令 ≥10 + 弱口令、修改口令换新 salt/新恢复码、`l2_state` 用 `local_dek` 加密落盘；缺：失败退避、启用/改口令的覆盖提示、关闭以解锁态代口令校验 | `l2-service.ets:31,90-125,139-197`；`core/backup.ts:69-79,85`；`core/password.ts:31-50`；`Index.ets:967-988` |
| 备份容器（L2 块完整性） | ✓ `sealL2` 写全 `kdf/wrapped_dek/verifier/recovery_kdf/recovery_wrapped`；`validateContainer` 对 L2 强制五块齐全并对 `iter ≥ 600000`、salt 16B/nonce 12B/tag 16B 校验；`openL2` 先 `validateContainer` | `backup-service.ets:68-88`；`core/backup.ts:143-185`；`test-backup.mjs`（l2 缺失/iter 过低/nonce 长度用例通过） |
| 迁移码编解码与限制 | 分层拒绝/跳过完整 ✓；最大值/上限/protobuf 边界 ✓；encode 每码 10 条/分批/version=1 ✓；singular 重复取末值 ✗；多余 query 参数被忽略 ✗；不等价于"只有一个 data 参数"的整码拒绝；UI 未展示 skipped、无批次生命周期 | `core/migration.ts:223-379, 383-429` |
| 剪贴板 30 秒清理 | ✓ 写后 30s 读主文本比对一致才 `clearDataSync()` | `Index.ets:361-384` |
| 防窥 / 隐私模式 / 超级隐私 | 防窥订阅 + 初始态 + 蒙层 ✓（未 await 首帧、无 chip）；隐私模式全局开关、忽略返回值、无页面矩阵、恢复码页未例外 ✗；超级隐私 ✓ | `system-security.ets:10-99`；`Index.ets:469-474, 687-692, 999-1008, 1109-1114` |
| 删除 / 清空确认规则 | ✓ 条目删除仅确认、清空仅确认、无墓碑；✗ 清空未清 `aa_l2` 与内存 L2 DEK | `Index.ets:663-671, 748-756, 822-834`；`vault-store.ets:101-106` |
| 不可编辑 / 允许重复 | ✓ 无编辑页/替换密钥；添加与导入均不查重 | `Index.ets:314-346, 427-467, 627-676` |
| 显示码开关不持久化 | ✓ 默认 false、锁定复位、不落入 settings | `Index.ets:37,499,571-573`；`vault-store.ets:53-77` |
| 宽限期逻辑 | 0 秒默认 ✓；**>0 秒路径缺陷**：后台 JS 定时器挂起时 `onFgSignal()` 无条件 `clearTimeout` → 实际离场超过宽限期返回仍保持解锁。应以"后台时间戳 + 前台比较"判定 | `Index.ets:476-494`；`EntryAbility.ets:12-18` |

## 4. 分级意见

### 4.1 blocking（机械判据：测试失败 / 编译失败 / 声称与实现矛盾）

**无。** 实测 150/150 测试通过，clean 构建成功；`app/IMPLEMENTATION.md` 的"已实现"表与代码逐行核对一致，"未完成"表已如实披露桩传输、无证明、无 HUKS 用户认证访问控制、无 17 预览页、无留痕、无退避等。唯一措辞存疑处见 I-07（不构成矛盾）。

### 4.2 should-fix（记入债务，不阻塞；按建议优先级排序）

| # | 优先级 | 位置 | 问题 | 建议 |
|---|---|---|---|---|
| S-01 | 高 | `service/key-manager.ets:36-47`；`pages/Index.ets:290-305, 93-117` | `aa_vault_key` 未配置 HUKS 用户认证访问控制；`authToken` 未取用；认证仅为 UI 路由门，`local_dek` 可在未认证路径解出（AC-05） | 为密钥加 `HUKS_TAG_USER_AUTH_TYPE`（PIN/FACE）+ access control/challenge，解锁后把 `res.token` 传入 HUKS 会话；将 `boot()` 的 `loadItems` 推迟到认证成功之后 |
| S-02 | 高 | `pages/Index.ets:905-936, 879-888` | 云端三类破坏性操作（覆盖上传/覆盖本机/删除云端）只有 AlertDialog，无系统身份认证（AC-15 / D40） | 抽出 `reauthenticate()`（PIN 保底 + FACE ATL4）供三处调用，认证失败/取消不执行 |
| S-03 | 高 | `pages/Index.ets:744-745, 808-820, 496-509, 1054-1083` | 转移二维码生成前无系统 PIN 门槛（AC-24 / D13）；`lockNow()` 未清 `transferUris`（锁屏/后台不清码）；无导出留痕 | `buildTransfer` 前置 `userAuth` PIN 认证并在成功后生成；`lockNow`/切页/后台清空 `transferUris` 与 `transferIdx`；每次生成追加留痕记录 |
| S-04 | 高 | `pages/Index.ets:469-474, 999-1008`；`service/system-security.ets:10-20` | 隐私模式全局开关、忽略返回值、不等待成功即渲染；无页面级矩阵；恢复码页仍开隐私模式（截屏受限，与 AC-25/AC-26 相反） | 实现单一引用计数控制器；敏感页 `await setPrivacyMode(true)` 成功后才渲染敏感内容，失败显示错误且不渲染；恢复码页显式例外关闭并在离开时恢复 |
| S-05 | 中 | `pages/Index.ets:476-494`；`entryability/EntryAbility.ets:12-18` | 宽限期 >0 时后台计时器被挂起 + 前台无条件清定时器 → 超时返回仍解锁 | 记录 `backgroundAt`，`onFgSignal` 时比较 `Date.now()-backgroundAt > graceSeconds*1000` 则直接 `lockNow()` |
| S-06 | 中 | `pages/Index.ets:314-346, 538-545, 644-645, 709` | 手动添加仅 SHA1/6 位/30 秒；无 3+3 / 4+4 分组；无 ≤5s 告警色与倒计时环；7 位错误码未映射中文提示（AC-07） | 表单加算法/位数/周期高级项（6/8、15–120 整数）；展示层按位数分组、≤5s 变色并加环；错误码→中文文案表 |
| S-07 | 中 | `service/l2-service.ets:139-152`；`pages/Index.ets:797-806` | L2 口令失败无退避计数（5 次 30s 起倍增、上限 5min、落盘、跨重启、成功/清空复位；UI-AC-13） | 在 `L2Service` 加持久化失败计数与 `nextAllowedAt`，命中时返回 47 退避态 |
| S-08 | 中 | `service/backup-controller.ets:40-52, 59-74`；`service/cloud-transport.ets:63-71` | 缺 CAS（`If-Match`/`VERSION_MISMATCH`/409 无改动）、幂等键、密钥证明、服务端托管 L1 密钥；L1 密钥本机随机明文存 Preferences（AC-16/17/18） | 扩展 `CloudTransport` 契约带 `expectedVersion`/`idempotencyKey`/`attestation`；L1 密钥改为会话内取用、仅内存；实现 HUKS `attestKeyItem` + challenge 流程 |
| S-09 | 中 | `pages/Index.ets:840-939`；`service/backup-controller.ets:77-92` | 缺 24 数据对照、空库自动下载、25 的确认+系统认证、登录/退出、换账号确认；上传后未更新 `lastBackupAt`；恢复未采用云端 `vault_id`（AC-13/14/21/22） | 按 backup §4.1–4.3 补齐流程编排，`last_backup_at` 与 `vault_id` 回写 |
| S-10 | 中 | `pages/Index.ets:401-425, 444-467`；`core/migration.ts:349-365` | 批量导入用 AlertDialog 概括确认，未展示 valid/skipped 计数（非 17 预览页）；无内存批次生命周期（10 个 batch_id、合计 2000、重复 `(batch_id,batch_index)` 忽略、锁屏/后台清空）；`importMigration` 固定 `period:30`（迁移格式无该字段，符合） | 增加 17 预览页（有效/跳过及原因计数、取消不改数据）与内存批次表，锁屏/后台清空 |
| S-11 | 中 | `pages/Index.ets:822-834`；`service/vault-store.ets:101-106` | 清空本机未清 `aa_l2` 中的 `l2_state`、未清内存中的 L2 DEK 与 `aa_dev_backup` 残留（AC-11 / ui v0.3 §5.5 清空范围） | `clearLocal()` 追加 `l2.disable()`、`l2.lock()`、删 `aa_dev_backup` 键 |
| S-12 | 中 | `service/vault-store.ets:41-43`；`service/key-manager.ets:134-136`；`service/system-security.ets:39-41,45-46,70-72,84-86`；`service/l2-service.ets:62-64`；`pages/Index.ets` 全文 | 静默吞异常（`loadItems` 解密失败返回 `[]`，随后任一保存会把仓库覆盖为新集合，存在数据丢失路径）；全工程无全局崩溃捕获（AGENTS.md 铁律） | `loadItems` 失败上抛并显示错误态、禁止写入；加全局 `errorManager`/`AppStorage` 崩溃捕获；把可恢复失败与致命失败分级处理 |
| S-13 | 低 | `pages/Index.ets:333-336, 433-437`；`core/backup.ts:112` | 条目 `issuer/account` 无字符/字节上限校验，可存入超出 payload 限制的条目，导致后续 `sealL1/sealL2` 校验抛 `ITEM_TEXT_TOO_LONG` | 在添加/导入入口统一执行 `issuer ≤64 字符/256 字节、account ≤128 字符/512 字节` |
| S-14 | 低 | `core/migration.ts:296-298, 354-362, 368-379` | decoder 对 singular 字段重复出现取末值（规范取首个）；`parseMigrationUri` 忽略 `data` 以外 query 参数（规范：只有一个 data 参数，违反则整码拒绝）；`buildMigrationUris` 不跳过超限条目并计数 | 首次赋值生效；对非 `data` 参数判 `INVALID_URI`；encode 前按 §1.2 上限过滤并统计 |
| S-15 | 低 | `pages/Index.ets:771-795, 949-965, 967-979, 990-1052` | 启用/修改口令无覆盖与旧口令保护提示、无立即上传引导；关闭 L2 以 `isUnlocked()` 代理"当前口令"校验；启用前无 20 确认、L2 设置无知晓勾选 | 补提示文案与确认；关闭前重新 `verifyPassphrase` |
| S-16 | 低 | `pages/Index.ets:511-526, 571-573`；全仓 | 无防窥 chip（开启时应显示）；无 27 独立页；Gate 未自动 start 一次、无"重新检测认证方式"；显示码开关不在"+"菜单 | 按 ui v0.3 §5.1/§5.4/§5.8 补齐 |
| S-17 | 低 | `core/password.ts:8-14` | 弱口令表仅 32 条（规范"内置 Top-1000 短黑名单"）；未做"与恢复码相同"校验（本实现恢复码后生成，无对比对象） | 扩充为 Top-1000 表或说明降级接受 |

### 4.3 info

- **I-01** 锁定态 `boot()` 已 `loadItems()` 并每秒 `refreshCodes()`（`Index.ets:93-117`），未渲染但内存常驻；S-01 修复时一并推迟到认证后。
- **I-02** 无设备端自动化测试（ohosTest/hypium 未接）；HUKS、crypto-harmony、Scan Kit、dlpAntiPeep、superPrivacyMode、QRCode 均待真机验证（IMPLEMENTATION.md #14）。
- **I-03** Node 测试只覆盖 `core/*.ts` 纯逻辑；`service/`（HUKS、L2 密码学路径、备份封装/解封）无自动化证据。
- **I-04** 代码内无 `@anchor.test` / `@anchor.idk` 标注（AGENTS.md 铁律：声称需可验证实践锚）。
- **I-05** 剪贴板 30 秒清理用 `setTimeout`，进程被杀丢失（IMPLEMENTATION.md #13）。
- **I-06** unsigned HAP + 占位图标（构建只验证可编译，不验证可安装）。
- **I-07** `IMPLEMENTATION.md` 云传输行写"版本号、冲突 409"：桩实现只有 `BACKUP_EXISTS`（协议 §5 的 409 BACKUP_EXISTS 可对应），没有 `VERSION_MISMATCH`；建议措辞收窄为"单实体 + 版本号 + 覆盖冲突 BACKUP_EXISTS"。
- **I-08** 审查期间 HEAD 从 `6e912de` 前进到 `e97f122`（仅新增 `app/IMPLEMENTATION.md`），被审代码文件与 `6e912de` 相同；本意见以 `e97f122` 工作树为准。

## 5. 推荐状态

**推荐：保持 `draft`。**

- 机械门禁（测试/构建/自述一致性）通过，所以不出现 blocking。
- 但 30 条 AC 中 11 条未实现或与规范矛盾、7 条部分实现；其中 S-01（HUKS 用户认证访问控制缺失，认证仅 UI 层）、S-02（云端破坏性操作无系统认证）、S-03（转移二维码无 PIN 门槛 + 锁屏不清码）、S-04（隐私模式 fail-open、恢复码页截屏受限）四条直接对应 AC-05/AC-15/AC-24/AC-25/AC-26，是产品安全约束的核心，而不是可选打磨项。
- 云端能力当前为本地桩（`StubCloudTransport` + 本机随机 L1 密钥 + `dev-<vaultId>` 占位 openid），AC-13..AC-22 的多数条目只能在真实通道接入后验收。

建议路径：先修 S-01..S-04（并顺带 S-05/S-11/S-12），再复跑 `bash tools/run-core-tests.sh` 与 clean 构建，提交第二轮实现审查后再议 `candidate`。`confirmed` 仅由宿主人类授予；本意见不含任何状态修改动作。

## 6. 复现命令

```bash
cd /home/Black/work/Anchorlaw-Authenticator
bash tools/run-core-tests.sh
cd app && /home/Black/Applications/harmonyos-clt/command-line-tools/bin/hvigorw clean --no-daemon \
  && /home/Black/Applications/harmonyos-clt/command-line-tools/bin/hvigorw assembleHap \
     --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
```
