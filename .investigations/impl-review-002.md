---
id: impl-review-002
kind: review
status: draft
created: 2026-12-19
owner: lead
reviewer: judge-impl-002（隔离 Judge，anchor.judge）
target: app/ 实现（ArkTS Stage 工程）与 app/IMPLEMENTATION.md，对照 acceptance-criteria-v0.1 / backup-protocol-v0.2 / migration-format-v0.2 / ui-design-v0.3
git_head: 0d18f30683f2947442439ba18398605b554fa833（审查期间由 5d8af84 前进一次，仅 app/IMPLEMENTATION.md 文档改动，代码文件未变；工作树干净）
previous: .investigations/impl-review-001.md（S-01..S-17）
---

# 实现审查意见 impl-review-002 —— S-01..S-17 复核 + AC-01..AC-30 复评

> 角色：隔离 Judge。本文件只出意见：不改代码、不改任何 status、不改 index.yaml。
> 三源核对：`.artifacts` 快照（四份规范均 `status: candidate`）、git 工作区（HEAD `0d18f30`，clean）、实测（core 测试 + clean HAP 构建）。
> 证据行号以 HEAD `0d18f30` 的 `app/entry/src/main/ets/...` 为准。

## 0. 核对基线与实测结果

| 项 | 实测 | 证据 |
|---|---|---|
| git | HEAD `0d18f30`（`docs: update implementation status after rounds 12-16`），工作树干净 | `git rev-parse HEAD`、`git status --short`（空） |
| 相对上一轮 | `e97f122..HEAD` 共 6 个提交：`72c39b0` `0b9c25b` `e97d6d8` `b50d546` `6acf3cb` `5d8af84`（+ `0d18f30` 文档）；改动 `Index.ets` +302、`EntryAbility.ets` +31、`l2-service.ets` +50、`vault-store.ets` +16、`IMPLEMENTATION.md` 10 行 | `git diff --stat e97f122..HEAD` |
| core 测试 | `bash tools/run-core-tests.sh` 退出码 0：Backup 17 / Migration 76 / Password 10 / TOTP 47 = **150 通过 / 0 失败** | `.tmp/judge002-tests.log` |
| HAP 构建 | `hvigorw clean` 后 `assembleHap ... --no-daemon`：`CompileArkTS` 2.66 s，`BUILD SUCCESSFUL`，退出码 0；产物 `entry-default-unsigned.hap` 488209 B（23:00 重新生成） | `.tmp/judge002-clean.log`、`.tmp/judge002-cleanbuild.log` |
| 构建告警 | 167 条 ArkTS WARN（`showToast` 已弃用、`Function may throw exceptions`、`crypto-harmony.ets` 解析告警）；`WARN: No signingConfig found for product default`（unsigned，README 已注明） | 同上 |
| 自述一致性 | `app/IMPLEMENTATION.md` 已实现表与"未完成"表经逐行核对与代码一致（见 §4.4 的 I-09/I-10 措辞项，不构成夸大） | `app/IMPLEMENTATION.md` |

**机械门禁**：测试通过、构建通过、自述与实现一致 → **blocking：无**（分级定义见 anchor-judge：仅测试失败 / 编译失败 / 声称与实现矛盾三类）。

## 1. 结论摘要

- S-01..S-17：**已解决 4 条**（S-02 / S-03 / S-05 / S-07）、**部分解决 8 条**（S-01 / S-04 / S-06 / S-09 / S-10 / S-11 / S-12 / S-13）、**未解决 5 条**（S-08 / S-14 / S-15 / S-16 / S-17）。
- AC-01..AC-30：**已实现 14 条**、**部分 10 条**、**未实现/不符 6 条**（上一轮为 12 / 7 / 11）。
- 本轮变化集中在"流程编排"：云端三类破坏性操作已加系统认证（AC-15 ✓）、转移二维码已加 PIN 门槛（AC-24 主体 ✓）、宽限期改为时间戳比较（S-05 ✓）、锁屏清码（✓）、隐私模式解锁首帧 fail-closed（✓）、L2 口令退避（✓）、空库自动恢复与 24 数据对照（部分 ✓）、全局错误捕获（部分 ✓）。
- **新发现的关键功能缺陷（S-18，高）**：云端 L2 容器自带 `l2` 块从未被恢复路径使用；`BackupController.restore` 只接受本进程内 `l2.getDek()`，新设备/关闭 L2 后本地无 `l2_state` → `L2_LOCKED` 永远无法解锁，AC-16（L2 上传→新设备→需口令/恢复码）与 AC-19（关闭 L2 后现有 L2 云端仍可用口令恢复）在当前实现下不可达。
- **新发现的行为缺陷（S-19，中）**：宽限期计时器在用户回到前台后仍按原截止时刻触发 `lockNow`，用户回到前台后正常使用会在"退后台时刻 + grace 秒"被强制锁定。
- 核心安全约束 S-01（HUKS 用户认证访问控制）、AC-17（CAS）、AC-18（密钥证明）、AC-20/21/22 仍未实现。
- **推荐状态：保持 `draft`**（理由见 §6）。

## 2. 上一轮意见 S-01..S-17 复核

| # | 上轮结论 | 本轮结论 | 证据（文件:行） | 说明 |
|---|---|---|---|---|
| S-01 | 未解决（高） | **部分** | `Index.ets:100-102`（`boot()` 已空，认证前不加载任何数据）；`Index.ets:534-546`（`onUnlocked` → 隐私模式成功后才 `loadVaultData`）；`service/key-manager.ets:36-47`（`ensureVaultKey` 仍只有 ALG/KEY_SIZE/PURPOSE/PADDING/GCM，**无 USER_AUTH_TYPE/AUTH_ACCESS_TYPE/AUTH_TIMEOUT**）；`Index.ets:266-330`（`res.token` 仍未取用、未传 HUKS） | 数据加载已推迟到认证成功之后（原 I-01 解决）；HUKS 用户认证访问控制与 authToken 喂 HUKS 未做 → AC-05 仍不满足 |
| S-02 | 未解决（高） | **已解决** | `Index.ets:1147`（覆盖上传：确认框 → `authThen`）、`Index.ets:1157`（覆盖本机）、`Index.ets:1166`（删除云端）；`Index.ets:571-603`（`authThen`：系统 UserAuthenticationKit，成功才执行 action，失败/取消不执行） | 三处云端破坏性操作均为 确认 + 系统认证 → AC-15 ✓；细节见 S-30（authThen 降级时仍带 FACE） |
| S-03 | 未解决（高） | **已解决（默认配置）** | `Index.ets:999-1001`（`buildTransfer` 先 `authThen([PIN])`）；`Index.ets:642-645`（`lockNow` 清 `transferUris/transferIdx/singleUri/batchSeen`）；`Index.ets:1301`（返回清 `transferUris`）；`Index.ets:1046-1050` + `vault-store.ets:101-115`（`appendAudit` 每次生成记一条） | 切后台在 grace>0 时延后到 grace 到期才清码（见 S-19 附注）；留痕写入 `aa_vault` 的 `audit_log`，未接系统云备份（AC-22 仍缺） |
| S-04 | 未解决（高） | **部分** | `Index.ets:536-541`（`await setPrivacyMode(true)` 失败 → `locked=true` + `gateError`，不加载数据 → 解锁首帧 fail-closed ✓）；`Index.ets:969, 1230, 1247`（恢复码展示关隐私模式、离开时恢复，**均未 await/未检查返回值** → 见 S-21）；`Index.ets:1223-1294`（页面级矩阵与单一控制器仍无；恢复码仍是 L2 页内分支，非独立整页） | AC-25 仍部分、AC-26 仍部分 |
| S-05 | 未解决（中） | **已解决**（引入 S-19） | `Index.ets:605-633`（`pendingLockAt` 时间戳；`onFgSignal` 比较剩余时间，过期直接 `lockNow`，未过期重排定时器） | 后台计时器挂起导致的超时不解锁已修复；但前景中定时器到点仍会锁定 → 新问题 S-19 |
| S-06 | 部分（中） | **部分** | `Index.ets:877-890`（手动添加：算法循环 SHA1/256/512、位数 6/8、周期 15–120 输入）；`Index.ets:146-151, 701, 806`（6→3+3 / 8→4+4 分组）；`Index.ets:702`（列表 ≤5s 变 `#ED6F21`）；`Index.ets:806-807`（详情无变色、无倒计时环）；`Index.ets:488`（错误码原样 toast） | 选项与分组已补齐；仍缺倒计时环（列表与详情）、详情 ≤5s 告警色、错误码→中文映射（7 位提示见 S-26） |
| S-07 | 未解决（中） | **已解决（主体）** | `l2-service.ets:55-85`（`fail_count`/`lock_until` 持久化在 `aa_l2`，5 次起 30s 倍增上限 300s）；`l2-service.ets:171-211`（`unlock`/`unlockWithRecovery` 检查退避、记录失败、成功清零）；`Index.ets:983-993`（UI 显示剩余秒） | 遗留：清空本机不复位计数（S-23）；`unlockWithRecovery` 退避时 UI 仍显示"恢复码错误"（`Index.ets:1213-1220`）；`unlock` 失败分支不清旧 DEK（S-24） |
| S-08 | 未解决（中） | **未解决** | `service/cloud-transport.ets:63-71`（`put` 只有 `cur!==null && !overwrite → BACKUP_EXISTS`，无 expected version / `If-Match` / `VERSION_MISMATCH` / Idempotency-Key）；`backup-controller.ets:40-52`（dev L1 key 本机随机 base64 明文存 `aa_dev_backup`）；全仓无 `attestKeyItem`/challenge/证书链 | AC-16 交叉设备、AC-17、AC-18 未达；IMPLEMENTATION.md #1/#2 已如实披露 |
| S-09 | 未解决（中） | **部分** | `Index.ets:548-569`（`checkCloudOnUnlock`：空库+云端有 → 自动 `doRestore`；本机非空+云端有 → 数据对照对话框，保持本机 / 用云端覆盖 → `authThen` → `doRestore`）；`Index.ets:1082-1120`（上传成功未写 `lastBackupAt`）；`backup-controller.ets:77-92`（恢复未采用云端 `vault_id`）；全仓无登录/会话/退出/换账号 | 24 数据对照与空库自动恢复在"解锁"时代替"登录"被触发 → 见 S-28；登录/退出/换账号、lastBackupAt、vault_id 采纳缺失 |
| S-10 | 部分（中） | **部分** | `Index.ets:452-479`（`batchSeen` `(batchId,batchIndex)` 去重 + 提示"该二维码已导入"）；`Index.ets:461-467`（AlertDialog 展示"第 x / y 个二维码 · 扫描到 N 个条目"+ 跳过计数与原因）；`Index.ets:645`（`lockNow` 清 `batchSeen`） | 仍是 AlertDialog 而非 17 独立预览页、无有效条目列表；无 10 batch_id / 合计 2000 上限与淘汰；切后台（grace>0）不清；batchId 缺省 0 的键冲突 → S-27 |
| S-11 | 部分（中） | **部分** | `Index.ets:1053-1066`（`clearLocal` 调 `l2.disable()` + `store.clearLocal()` + 重置状态）；`l2-service.ets:234-239`（删 `l2_state`、清 DEK）；`vault-store.ets:117-122`（`p.clear()` 清 `aa_vault` + `keys.clearAll()` 删 HUKS key/包裹） | `aa_dev_backup`（dev L1 key）与 `aa_l2`（fail_count/lock_until）残留 → S-23；`audit_log` 与条目同库被一并清掉（违反 §5.5"不删留痕"）→ S-22 |
| S-12 | 部分（中） | **部分** | `entryability/EntryAbility.ets:7-36`（`errorManager.on('error', observer)` + `onUnhandledException/onException` 写 `filesDir/crash.log`）；`vault-store.ets:33-44`（`loadItems` catch → `[]` 仍存在，`Index.ets:106` + 任一 `saveItems` 会覆盖）；`l2-service.ets:87-97`（`loadState` catch → `null`） | 全局崩溃捕获已加 ✓；静默吞异常仍存在，并新增 L2 状态读取失败 → `backup-controller.ets:63-70` 静默降级 L1 上传 → S-20 |
| S-13 | 低 | **部分** | `migration.ts:322-323, 424`（迁移条目 issuer ≤256B / name ≤512B、otpauth issuer ≤256B、label ≤128 字符）；`Index.ets:332-374`（`addItem` 对 issuer/account 无任何长度校验）；`Index.ets:492-507`（otpauth 路径 account 未显式限长） | 仅手动添加入口仍可存入超限文本 → 后续 `backup.ts:112` `ITEM_TEXT_TOO_LONG` 上传失败 |
| S-14 | 低 | **未解决** | `migration.ts:296-307`（singular 字段重复出现仍取末值）；`migration.ts:349-365`（`parseMigrationUri` 仍忽略 `data` 以外的 query 参数）；`migration.ts:368-379`（`buildMigrationUris` 不跳过超限条目、不计数） | 与 migration §1.1/§1.2 仍不一致 |
| S-15 | 低 | **未解决** | `Index.ets:952-977`（启用无 20 确认、无"下次上传将覆盖"提示与立即上传引导）；`Index.ets:1181-1197`（修改口令无"旧云端仍由旧口令保护"提示）；`Index.ets:1199-1211`（关闭 L2 仍以 `l2.isUnlocked()` 代理口令校验，未重新 `verifyPassphrase`） | → AC-19 部分、AC-20 未实现 |
| S-16 | 低 | **未解决** | 全仓无防窥 chip（`grep` 无）；`Index.ets:732-736`（显示码开关仍在 Vault 顶栏，不在"+"菜单）；Gate 无自动 `startAuth()` 一次、无"重新检测认证方式"按钮；无 27 独立页（`Index.ets:857-860` 就地提示） | 仍为低优先 UI 项 |
| S-17 | 低 | **未解决** | `core/password.ts:8-14`（弱口令表仍 32 条） | 未与恢复码比对（恢复码后生成） |

## 3. 验收判据 AC-01..AC-30 复评

| ID | 本轮状态 | 证据（文件:行） | 说明 |
|---|---|---|---|
| AC-01 | 已实现 | `Index.ets:1330-1331`（locked 只渲染 `gateView()`）；`Index.ets:100-102, 635-670`（认证前不加载；锁定清 items/codes） | ✓；附注：`fSecret` 表单态锁定时未清（S-25） |
| AC-02 | 已实现 | `Index.ets:244-264`（FACE 需 `credentialCount>0` 且 `available(FACE, ATL4)`；PIN 恒加）；`Index.ets:271-294, 302-305` | ✓；降级 trust level 时 FACE 仍在 authType（S-30） |
| AC-03 | 已实现 | `Index.ets:266-330`（取消/失败仅设 `gateError`，不自动重试）；`types.ts:25`（默认 `graceSeconds:0`）；`Index.ets:614-623`；`EntryAbility.ets:39-45` | 默认配置 ✓；grace>0 的缺陷见 S-19（属设置路径） |
| AC-04 | 已实现 | `Index.ets:301-325`（`userAuth.getUserAuthInstance` + `WidgetParam{title:'验证身份'}`） | 无 App 自绘认证控件 |
| AC-05 | **未实现 / 与规范不符** | `key-manager.ets:36-47`（无用户认证访问控制标签）；`Index.ets:309-322`（未取 `res.token`、未传 HUKS） | S-01 未解决 |
| AC-06 | 已实现 | `core/totp.ts:81-105`；`tools/tests/test-totp.mjs`（47 项通过，本轮复跑） | ✓ |
| AC-07 | 部分 | `Index.ets:877-890`（算法/位数/周期 ✓）；`146-151, 701, 806`（分组 ✓）；`702`（列表 ≤5s 变色 ✓）；`806-807`（详情无变色/环）；无任何倒计时环；`488`（错误码原样） | S-06 部分 |
| AC-08 | 已实现 | `key-manager.ets:88-110`（HUKS 生成/包裹/解包 `local_dek`）；`vault-store.ets:46-51`；`Index.ets:100-102`（初始化不依赖登录） | ✓（HUKS 访问控制缺口见 AC-05） |
| AC-09 | 已实现 | `Index.ets:38`（默认 false）、`638`（锁定复位）、`733-735`（开关）；`types.ts:16-22`（settings 无 showCodes） | ✓ 开关位置见 S-16 |
| AC-10 | 部分 | `Index.ets:480-486, 492-507`（单条 otpauth 扫码直接添加，不查重）；`Index.ets:448-479`（批量走 AlertDialog 预览：批次 x/y、条目数、跳过原因；**非 17 独立页、无有效条目清单**） | S-10 部分 |
| AC-11 | 已实现 | `Index.ets:819-840`（条目设置仅删除）、`827-836`（AlertDialog 确认）→ `376-387`；`settingsView:929-937`（清空仅确认）→ `1053-1066`；无编辑入口；无墓碑字段（`types.ts:3-14`） | ✓ 清空范围偏差见 S-22/S-23 |
| AC-12 | 已实现 | `vault-store.ets:33-51`（本机只用 `local_dek`）；`l2-service.ets` 仅被备份/设置路径调用 | ✓ 看码不碰 L2 |
| AC-13 | 部分 | `cloud-transport.ets:26-82`（单实体、本地 Preferences 桩）；`Index.ets:1140-1150`（不自动上传；有备份先确认）；`Index.ets:548-569`（空库+云端有 → 自动恢复） | 传输为桩；自动下载以"解锁"触发而非"登录"（S-28） |
| AC-14 | 部分 | `Index.ets:558-568`（24 数据对照：保持本机 / 用云端覆盖 → `authThen` → `doRestore`）；`Index.ets:1151-1159`（手动覆盖本机：确认 + 系统认证）；`backup-controller.ets:77-92`（不合并、整库替换） | 24 每次解锁都会弹（S-28）；25 未作为独立二次确认 |
| AC-15 | 已实现 | `Index.ets:1140-1168`（覆盖上传/覆盖本机/删除云端三处均 确认框 + `authThen` 系统认证，失败不执行） | ✓ S-02 已解决 |
| AC-16 | 部分 | `backup-controller.ets:77-92`（解密完成才 `saveItems` → 原子 ✓）；`backup-controller.ets:69` + `40-52`（L1 密钥本机随机明文存 Preferences，跨设备不可用）；`backup-controller.ets:81-88` + `l2-service.ets:171-191`（L2 只用本地已解锁 DEK；容器 `l2` 块从未被恢复路径消费 → 新设备永远 `L2_LOCKED`） | **新缺陷 S-18** |
| AC-17 | 未实现 | `cloud-transport.ets:63-71`（无 expected version / 无 409 VERSION_MISMATCH）；`backup-controller.ets:59-74`（不读 meta.version） | S-08 未解决 |
| AC-18 | 未实现 | 全仓无 `attestKeyItem` / challenge / 签名 / 证书链；`cloud-transport.ets` 无证明字段 | S-08 未解决 |
| AC-19 | 部分 | `Index.ets:1282-1290`（29 确认）→ `1199-1211`（`l2.isUnlocked()` 代理口令校验）；`l2-service.ets:234-239`（删 `l2_state`）；上传在 `l2State===null` 时走 L1 ✓ | 验证口令未真正校验（S-15）；关闭后现有 L2 云备份无法再恢复（S-18） |
| AC-20 | 未实现 | `Index.ets:952-977`（启用无"下次上传将覆盖"提示）；`1181-1197`（改口令无旧口令保护提示） | S-15 未解决 |
| AC-21 | 未实现 | 无登录/会话/退出代码；`Index.ets:1068-1070`（`devOpenid()` = `'dev-'+vaultId'` 占位） | IMPLEMENTATION.md #6 |
| AC-22 | 未实现 | `module.json5:1-35` 无 BackupExtensionAbility；`vault-store.ets:101-115`（留痕存加密 `aa_vault` 而非系统云备份留痕目录，且清空本机被删） | 部分（留痕记录已有）；S-22 |
| AC-23 | 已实现 | `Index.ets:1315`（核对提示原文）；`1034-1051`（生成前无预检、不弹不兼容窗）；`1330-1350` 无 31 弹窗 | ✓ 超限条目跳过未做（S-14） |
| AC-24 | 已实现（默认配置） | `Index.ets:999-1001`（PIN 门槛 ✓）；`1297-1325`（无倒计时 ✓、无复制/保存 ✓）；`642-645, 1301`（清码 ✓）；无剪贴板/落盘/日志密钥 | 切后台在 grace>0 时延后清码（S-19 附注）；留痕只记计数 ✓ |
| AC-25 | 部分 | `Index.ets:536-541`（解锁首帧 fail-closed ✓）；`Index.ets:969, 1230, 1247`（恢复码例外 + 恢复时不 await/不检查 → S-21）；无页面级矩阵/单一控制器；`settings/backup` 等"关"页也被开启隐私模式 | 部分 |
| AC-26 | 部分 | `Index.ets:1237-1250`（恢复码内嵌 L2 页；无勾选禁用；无复制按钮 ✓；允许截屏 ✓） | 非独立整页、无"未勾选下一步禁用" |
| AC-27 | 部分 | `system-security.ets:28-48`（先查询初始态再订阅；`on('dlpAntiPeep')`）；`Index.ets:543`（`antiPeep.start` 在 `loadVaultData` 之后调用 → items 已先渲染，首帧未命中）；`Index.ets:1353-1358`（蒙层）；全仓无 chip | 首帧与 chip 仍缺 |
| AC-28 | 已实现 | `Index.ets:852-860`（超级隐私模式时扫码按钮禁用 + 就地提示）；`system-security.ets:63-98`（初始查询 + 订阅）；手动输入/相册可用 | 无独立 27 页（就地提示） |
| AC-29 | 已实现 | `Index.ets:389-412`（写入 → Toast → 30s 后比对主文本一致才 `clearDataSync()`） | ✓ 进程被杀丢计时（IMPLEMENTATION.md #13） |
| AC-30 | 部分 | `core/migration.ts:223-338`（分层拒绝/跳过；76 项测试通过）；`296-307` 末值问题、`349-365` 额外参数、`368-379` 超限不跳过；无真机 11 项验证记录；`Index.ets:461-489` 跳过/错误文案为英文码 | S-14 未解决 |

统计：已实现 14（01/02/03/04/06/08/09/11/12/15/23/24/28/29）、部分 10（07/10/13/14/16/19/25/26/27/30）、未实现/不符 6（05/17/18/20/21/22）。

## 4. 本轮新发现问题（S-18 起）与 info

### 4.1 新问题（should-fix / info）

| # | 级别 | 位置 | 问题 | 建议 |
|---|---|---|---|---|
| S-18 | **高** | `service/backup-controller.ets:77-92`、`service/backup-service.ets:84-88`、`service/l2-service.ets:171-211` | 云端 L2 容器里的 `l2` 块（`kdf`/`wrapped_dek`/`verifier`/`recovery_kdf`/`recovery_wrapped`，`backup-service.ets:73-79` 写入）从未被恢复路径消费：`restore()` 只认本进程 `l2.getDek()`，而 `l2.unlock()`/`unlockWithRecovery()` 只读本地 `l2_state`。新设备或关闭 L2 后本地无 `l2_state` → 永远 `L2_LOCKED`，"用口令/恢复码恢复云端 L2 备份"不可达（AC-16、AC-19） | 增加 `unlockContainerL2(container.l2, passphrase|recoveryCode)`：按容器内 `kdf`/`recovery_kdf` 派生、验 `verifier`、解 `wrapped_dek`/`recovery_wrapped`，不依赖本地状态；恢复成功后可选采纳该 l2 块与 payload `vault_id` |
| S-19 | 中 | `pages/Index.ets:605-633`（`scheduleGraceLock`/`onLockSignal`/`onFgSignal`） | 宽限 >0 时：退后台 t0 设 `pendingLockAt=t0+grace`；用户 t0+5 回前台（`onFgSignal` 见剩余 25s → `scheduleGraceLock(25s)`），之后正常使用；到 t0+grace 定时器仍触发 `lockNow()` → 用户在前台使用中被强制锁定。语义应为宽限只覆盖"后台时长"，回前台即消费/取消 | `onFgSignal` 查到未超时时清 `pendingLockAt` 并 `clearTimeout(graceTimer)`（不再重排）；或在定时器回调里判断应用是否处后台（`AppStorage` 前后台标志）再决定锁定 |
| S-20 | 中 | `service/l2-service.ets:87-97`、`service/backup-controller.ets:59-70`、`service/vault-store.ets:33-44` | `loadState()` catch → `null` 被当作"未启用 L2" → 上传静默降级为 L1（用 dev key 明文等价加密）；`loadItems()` catch → `[]` → 任一 `saveItems` / `upload` 以空集合覆盖，数据丢失路径仍在 | 区分"不存在"与"读取/解密失败"：失败抛专用错误并禁止上传/写入；`upload` 用内存 `items` 并做失败态阻断 |
| S-21 | 中 | `pages/Index.ets:1230, 1247, 969` | 恢复码展示结束后 `setPrivacyMode(true)` 以 fire-and-forget 调用且不查返回值；失败时后续设置/详情/备份页在无窗口隐私模式下渲染（fail-open；AC-25 只在解锁首帧 fail-closed） | 复用解锁时的 `await` + 检查路径；失败则回锁/显示错误；按 §5.10 引入引用计数控制器 |
| S-22 | 低 | `service/vault-store.ets:101-115, 117-122` | 导出留痕 `audit_log` 存在 `aa_vault`，`clearLocal()` 的 `p.clear()` 会把它一并删掉；ui-design §5.5 明确"清空本机不删除导出留痕（留痕不可删）" | 留痕放独立 Preferences 文件/目录（不随 `aa_vault` clear），并纳入系统云备份同步范围 |
| S-23 | 低 | `service/l2-service.ets:234-239`、`pages/Index.ets:1053-1066`、`service/backup-controller.ets:40-52` | 清空本机后 `aa_l2` 中 `fail_count`/`lock_until` 未复位（规范："清空本机或成功解锁后复位"）；`aa_dev_backup` 的 dev L1 key 仍残留（S-11 遗留） | `l2.disable()` 或 `clearLocal()` 追加 `clearFailures()` + `p.clear()`；清 `aa_dev_backup` |
| S-24 | 低 | `service/l2-service.ets:171-191`（178-181 分支） | `unlock()` 在会话已解锁时再次输入错误口令：返回 false 但 `this.dek` 未清 → UI `l2Unlocked=false` 而服务仍持旧 DEK，上传/恢复继续可用 | 失败分支先 `this.dek = null` |
| S-25 | 低 | `pages/Index.ets:635-670` | `lockNow()` 未清 `fSecret`/`fIssuer`/`fAccount`/`formError`（`l2Pass`/`l2NewPass` 已清 ✓）→ 解锁后手动添加页仍预填旧密钥明文 | 锁定同时清空表单态 |
| S-26 | 低 | `pages/Index.ets:461-464, 488, 1213-1220` | 跳过原因与解析错误码（`HOTP`、`ISSUER_TOO_LONG`、`URI_TOO_LONG`、`UNSUPPORTED_7_DIGITS`）与恢复码退避都直接以英文/统一文案展示，未映射中文提示（AC-07/AC-30 文案） | 错误码→中文文案表；恢复码路径先查 `getBackoffRemaining()` |
| S-27 | 低 | `pages/Index.ets:83, 450-456, 471-477, 645` | `batchSeen` 无 10 个 `batch_id` / 合计 2000 条上限与淘汰提示；`batchId` 缺省 0 时不同导出批次共享键位；只在 `lockNow` 清（grace>0 切后台不清） | 维护批次表（上限+最旧淘汰+提示）；缺省 `batch_id` 按 (batchSize, batchIndex, 首个 secret 哈希) 区分；`onBackground` 单独清暂存 |
| S-28 | 低 | `pages/Index.ets:534-569` | `checkCloudOnUnlock` 每次解锁都查云端并在本机非空时弹 24 对话框（设计：24 仅在登录时）；空库自动恢复 L2 时 `l2Unlocked` 恒为 false（`lockNow` 复位），永远提示"先到 L2 页面解锁"且无自动重试入口 | 以登录/账号会话状态驱动（或记录"已提示过"）；L2 解锁成功后可选重跑空库自动恢复 |
| S-29 | 低 | `pages/Index.ets:1082-1094`、`service/backup-controller.ets:77-92` | 上传成功后未写 `settings.lastBackupAt`；恢复未采用云端 `vault_id`（备份协议 §4.3） | 上传成功回写 `lastBackupAt`（先更新 settings 再 `saveSettings`）；恢复后采纳 payload `vault_id` |
| S-30 | 低 | `pages/Index.ets:571-603`（575-584）、`266-294` | `authThen`/`startAuth` 在 ATL4 无可用方式时降级到 ATL3..ATL1，却仍把 FACE 留在 `authType` 数组中（与"人脸只接受 ATL4"的意图不一致）；`authThen` 无并发保护 | 降级时从 types 移除 FACE；`authThen` 加 busy 标志 |

### 4.2 info

- **I-09** `app/IMPLEMENTATION.md` 第 23 行"onForeground 取消"已与代码不符（现为 `onFgSignal` 按 `pendingLockAt` 重排/锁定）；第 41 行"未实现恢复码页可截屏例外"偏保守（代码 `Index.ets:969/1230/1247` 确实关闭了隐私模式，只是无页面级控制器）。建议措辞更新，不构成夸大。
- **I-10** `app/IMPLEMENTATION.md` 第 20 行"版本号、冲突 409"对应桩里的 `BACKUP_EXISTS`，仍无 `VERSION_MISMATCH`（与 review-001 I-07 相同，措辞可收窄）。
- **I-11** `EntryAbility.ets:18-24` 的 `onUnhandledException`/`onException` 只是普通方法，globals 捕获依赖的是 `errorManager.on('error', observer)`（`EntryAbility.ets:28-36`），已注册 ✓；`crash.log` 写入 `filesDir`（明文，仅含消息与堆栈）。
- **I-12** `Index.ets:1042` `batch_id` 用 `Math.random()`（非 CSPRNG）；仅作批次标识，非安全敏感，但可换 `randomBytes(4)`。
- **I-13** `Index.ets:1046-1050` + `vault-store.ets:112-114` 留痕写入失败被静默吞掉（"不阻塞主流程"的注释已说明）。
- **I-14** `Index.ets:93-98` `aboutToDisappear` 只清计时器，未 `antiPeep.stop()`/`superPriv.stop()`（页面销毁时泄漏监听）。
- **I-15** `l2-service.ets:138-157` `enable()` 未重置 `fail_count`/`lock_until`：若上一份 L2 状态在退避期内被停用/清空后重新启用，旧 `lock_until` 仍生效。
- **I-16** 仍无 `@anchor.test`/`@anchor.idk` 标注；无设备端自动化测试；HUKS/crypto/dlpAntiPeep/superPrivacy/ScanKit/QRCode 仍待真机（IMPLEMENTATION.md #14）。core 测试 150 项仅覆盖 `core/*.ts`。
- **I-17** 构建 167 条 ArkTS WARN（多为 `showToast` 弃用与"Function may throw exceptions"），上一轮即存在，非新增失败。

## 5. 分级汇总

### 5.1 blocking

**无。** 依据：`bash tools/run-core-tests.sh` 150/150 通过；clean `assembleHap` `BUILD SUCCESSFUL`（退出码 0）；`app/IMPLEMENTATION.md` 未发现与代码矛盾的夸大声称。

### 5.2 should-fix（不阻塞，记入债务；高优先排前）

高：S-01（AC-05 HUKS 用户认证访问控制）、S-18（L2 云端恢复不可达）。
中：S-04 遗留 + S-21（隐私模式恢复不 await）、S-06（详情/环/文案）、S-07 遗留 S-23/S-24、S-08（CAS/证明/L1 密钥）、S-09 + S-28/S-29、S-10 + S-27、S-12 遗留 + S-20、S-13（手动添加上限）、S-19（宽限定时器）、S-30（FACE 降级）。
低：S-14、S-15、S-16、S-17、S-22、S-25、S-26。

### 5.3 info

I-09 .. I-17（见 §4.2）。

## 6. 推荐状态

**保持 `draft`。**

- 机械门禁（测试 / 编译 / 自述一致性）全过 → 无 blocking。
- 但 30 条 AC 中仍 10 条部分、6 条未实现：AC-05（HUKS 用户认证访问控制，S-01）、AC-16/AC-19（L2 云端恢复路径，S-18）、AC-17/AC-18（CAS + 密钥证明，S-08）、AC-20（L2 覆盖提示）、AC-21（登录/会话/退出）、AC-22（系统云备份留痕）。其中 S-01、S-18 是产品安全约束的核心，不宜留到交付前。
- 本轮新增回归面集中在编排层（S-19 强制锁定、S-21 隐私模式 fail-open、S-20 静默降级），建议先关闭 S-18、S-19、S-21、S-20、S-24，再复跑 `bash tools/run-core-tests.sh` 与 clean 构建后提交第三轮实现审查再议 `candidate`。
- `confirmed` 仅由宿主人类授予；本意见不含任何状态修改动作。

## 7. 复现命令

```bash
cd /home/Black/work/Anchorlaw-Authenticator
bash tools/run-core-tests.sh
cd app && /home/Black/Applications/harmonyos-clt/command-line-tools/bin/hvigorw clean --no-daemon \
  && /home/Black/Applications/harmonyos-clt/command-line-tools/bin/hvigorw assembleHap \
     --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
```
