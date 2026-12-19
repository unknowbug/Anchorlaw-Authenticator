---
id: impl-review-003
kind: review
status: draft
created: 2026-12-19
owner: lead
reviewer: judge-impl-003（隔离 Judge，anchor.judge）
target: app/ 实现（ArkTS Stage 工程）与 app/IMPLEMENTATION.md，对照 acceptance-criteria-v0.1 / backup-protocol-v0.2 / migration-format-v0.2 / ui-design-v0.3
git_head: ead7ff3786329a9d1b52ac4395b851e12d8b42bc（审查快照；审查期间 HEAD 前进到 eefb406，见 §0.2）
previous: .investigations/impl-review-002.md（S-01..S-17 复核 → S-18..S-30）
---

# 实现审查意见 impl-review-003 —— S-18..S-30 复核 + AC-01..AC-30 复评

> 角色：隔离 Judge。本文件只出意见：不改代码、不改任何 status、不改 index.yaml。
> 三源核对：`.artifacts` 快照（四份规范均 `status: candidate`）、git HEAD + 工作区、实测（core 测试 + clean HAP 构建）。工作区不一致处按 §0.2 以 HEAD 为准并标注。
> 证据行号以 HEAD `ead7ff3` 的 `app/entry/src/main/ets/...` 为准。

## 0. 核对基线与实测结果

### 0.1 实测

| 项 | 实测 | 证据 |
|---|---|---|
| git | 审查快照 HEAD `ead7ff3`（`docs: device verification record (Mate 60)...`）；开始时工作树干净。审查结束前 Lead 提交了 `eefb406`（见 §0.2） | `git rev-parse HEAD`（`.tmp/judge003-head.txt`）、`git status --short`（开始时为空） |
| 相对 review-002 基线 | `0d18f30..HEAD` 共 15 个提交；`git diff --stat`：`Index.ets` +1199/-、`l2-service.ets`、`backup-controller.ets`、`vault-store.ets`、`key-manager.ets`、`migration.ts`、`module.json5`、19 个 SVG 资源、`tools/tests/test-migration.mjs` +20；另有 `.investigations/device-2026-12-19/` 3 张真机截图 | `git log --oneline 0d18f30..HEAD`、`git diff --stat 0d18f30..HEAD` |
| core 测试 | `bash tools/run-core-tests.sh`：退出码 0；Backup 17 / Migration 80（含 S-14 新用例）/ Password 10 / TOTP 47 = **154 通过 / 0 失败** | `.tmp/judge003-tests.log` |
| HAP 构建 | `hvigorw clean --no-daemon` → `assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon`：`CompileArkTS` 3.541 s，`BUILD SUCCESSFUL in 5 s 462 ms`，`EXIT=0`；产物 `entry-default-unsigned.hap` **651242 B**（23:59 由本次构建生成） | `.tmp/judge003-cleanbuild.log` |
| 构建告警 | 164 条 `ArkTS:WARN` + 1 条 `WARN: No signingConfig found for product default`（unsigned，README 已注明）；无 ERROR | 同上 |
| 同时性观察 | 审查开始后，`app/entry/src/main/ets/pages/Index.ets` 被 Lead 改动（5 行）：备份页首次上传、覆盖上传、恢复覆盖、删除云端改为 `authThen([PIN])`（PIN-only），并同步改写 `ui-design-v0.3.md`（D46 / UI-AC-29）；随后提交为 `eefb406`（00:01:56），并触发另一次构建（HAP 651944 B）。本审查的行号与结论基于 HEAD `ead7ff3` 快照 | `git show --stat eefb406`、`git diff`（见 §0.2） |

### 0.2 三源差异（以 HEAD 为准）

- 审查开始时（23:59）工作树干净；审查中（00:00-00:01）`Index.ets` 出现未提交改动（+5/−5），随后以 `eefb406` 提交（`fix(auth): all cloud ops ... use PIN-only system auth; design doc D46 + UI-AC-29 updated`）：`Index.ets` 1347-1350、1413-1417（`ead7ff3` 行号）由 `doUpload(false)` / `authThen(this.chooseAuthTypes(), …)` 改为 `authThen([userAuth.UserAuthType.PIN], …)`，`ui-design-v0.3.md` 同步 +9/−4（新增 D46、改写 UI-AC-29）。行数未变，本文所有 `Index.ets:N` 引用对 `ead7ff3` 与 `eefb406` 均成立，但 1347-1350/1413-1417 的内容以 `eefb406` 为准。本审查未对该新提交做独立评审（其自带「verified PIN prompt on device」声明未在本轮复核）；AC-15 的认证方式从「系统认证（可用类型）」改为「PIN-only」是否覆盖了「系统身份验证」要求，留给 Lead/下一轮审查确认（`Index.ets:1483-1485` 的转移二维码生成同样为 PIN-only）。
- `.investigations/impl-review-003.md` 未登记在 `.artifacts/index.yaml`（按约定 index 由 Lead 单写，本轮只落审查文件）。

**机械门禁**：测试 154/154 通过、clean 构建 `BUILD SUCCESSFUL` → 无「测试失败 / 编译失败」类 blocking；「声称与实现矛盾」有 2 条（B-1、B-2，见 §5.1）。

## 1. 结论摘要

- S-18..S-30：**已解决 5 条**（S-19 / S-24 / S-30(FACE 部分) / S-28(触发频率) / S-29(lastBackupAt)）、**部分 8 条**（S-18 / S-20 / S-21 / S-26 / S-28 / S-29 / S-15 / S-14）、**未解决 4 条**（S-22 / S-23 / S-25 / S-27）+ S-26 部分。其余 S-01/S-04/S-06/S-08/S-09/S-10/S-11/S-12/S-13/S-16/S-17 维持 review-002 状态（见 §2.2）。
- **本轮核心新发现（B-1，blocking：声称与实现矛盾）**：新加的「新设备用云端容器 l2 块解锁」路径把 AAD 绑在**本地 `vaultId`** 上，而新设备/清空本机后的 `vaultId` 是新 UUID，云端 l2 块是在旧 `vaultId` 下封装的 → `unlockFromBlock` 必然解密失败并记一次失败退避，UI 显示「口令错误」。同时 `restore()` 仍不采纳 payload 的 `vault_id`（backup-protocol §4.3 要求）。`IMPLEMENTATION.md:61` 把该能力记为「已补齐」，与实际行为矛盾。
- **B-2（blocking：声称与实现矛盾，局部）**：`IMPLEMENTATION.md:64` 称「隐私模式失败 fail-closed；恢复码展示临时允许截屏（await 成功才恢复）」。`ackRecovery` 在 `setPrivacyMode(true)` 失败时只弹 Toast 后继续跳设置页（fail-open）；`changeL2Pass` 路径展示新恢复码前根本没有关闭隐私模式。
- 新增 should-fix：S-31（锁定后对话框蒙层仍渲染、按钮仍可触发清空本机/恢复/导入）、S-32（grace>0 时退后台不再清除转移二维码/显示码开关）、S-33（改口令后恢复码不可截屏）、S-34（清空本机后 `cloudCheckDone=true` 永久跳过空库自动下载）。
- AC-01..AC-30：**已实现 14 条**、**部分 11 条**、**未实现/不符 5 条**（上一轮 14 / 10 / 6）。
- **推荐状态：保持 `draft`**（理由与转 `candidate` 前提见 §6）。

## 2. review-002 的 S-18..S-30 复核

### 2.1 逐条

| # | 上轮级别 | 本轮结论 | 证据（文件:行） | 说明 |
|---|---|---|---|---|
| S-18 | 高 | **部分（仍不可达，B-1）** | `service/backup-controller.ets:77-85`（`unlockL2FromCloud` → `l2.unlockFromBlock(container.l2, pass)`、成功后 `adoptBlock`）；`service/l2-service.ets:152-169`（用 `verifierAad(this.vaultId)` / `wrappedDekAad(this.vaultId, block.kdf)` 解密）；`l2-service.ets:138-139`（块的 AAD 在 enable 时绑定当时 `this.vaultId`）；`vault-store.ets:73-82`（新设备 `getOrCreateVaultId` 生成新 UUID）；`Index.ets:190,194`（L2Service 用本地 `vaultId` 构造）；`backup-controller.ets:88-103`（restore 不采纳 payload `vault_id`）；`backup-service.ets:44,72`（body AAD 用 `container.vault_id`） | 云端容器 l2 块的 verifier/wrapped_dek AAD 绑定**上传设备**的 `vault_id`；新设备 `unlockFromBlock` 用**本机**新 `vault_id` 派生 AAD → GCM 校验失败 → 返回 false 且 `recordFailure()` → UI `Index.ets:1568-1569` 显示「口令错误」。同机「关闭 L2 后再恢复」因 `vaultId` 未变可过 AAD，但 `Index.ets:1638-1649` 只有在 `cloudL2Pending` 才出现云 L2 解锁入口，`disableL2`（1521-1544）不置 `cloudL2Pending`，手动恢复只提示「请先在 L2 页面输入口令解锁」→ 已禁用状态 L2 页只显示启用表单，**无入口**。另：云端 L2 解锁只有口令入口（1638-1649），**无恢复码入口**（backup-controller 只有 `unlockL2FromCloud(openid, passphrase)`），AC-16「口令/恢复码」不达。 |
| S-19 | 中 | **已解决**（副作用 → S-32） | `Index.ets:703-739`（`onFgSignal`：`pendingLockAt>0` 时清 `graceTimer` 且 `pendingLockAt=0`，只有 `left<=0` 才 `lockNow`；`scheduleGraceLock` 回调仍到点锁定） | 回前台未过期不再被强制锁定 ✓。退后台在 grace 内不再 `lockNow`，导致转移二维码/显示码开关跨后台保留 → 新 S-32 |
| S-20 | 中 | **部分** | `l2-service.ets:83-89`（`loadState` 不再 catch，读取失败抛出）；`backup-controller.ets:59-71`（`loadState` 抛错 → `doUpload` 捕获，`Index.ets:1260-1263` 显示失败，**不再静默降级 L1** ✓）；`vault-store.ets:33-41`（`loadItems` 抛出）；`Index.ets:180-189`（`loadVaultData` catch → `items=[]`、`settings=defaultSettings()`、Toast 后**继续进入可编辑的空库**）；`Index.ets:196-201`（`l2.loadState` 失败 → `l2Enabled=false` + Toast，随后 L2 页呈现「启用」表单，可覆盖原 `l2_state`） | 「读取失败不得静默当空」的上半段已修（上传失败而非降级）；但读取失败后仍以空库进入主界面，用户可添加/删除/上传（`saveItems` 覆盖 `items_box_v1`）→ 数据丢失路径仍在；L2 读取失败被当作未启用可被重新启用覆盖 |
| S-21 | 中 | **部分（B-2 的一部分）** | `Index.ets:1555-1560`（`ackRecovery`：`await setPrivacyMode(true)`，`!ok` 仅 Toast「隐私保护模式未能恢复」后照常 `page='settings'` → fail-open）；`Index.ets:1452`（`enableL2` 展示恢复码前 `setPrivacyMode(false)` 未 await，与设计一致地关隐私模式）；`Index.ets:1502-1519`（`changeL2Pass` 后 `l2Recovery` 非空但未关隐私模式，走同一 `l2View` 分支 1628-1637 展示） | 恢复码页回到正常页面时已「await + 检查」，但失败不阻断（无回锁/无错误页），后续页面在无窗口隐私模式下渲染；仍无页面级矩阵/单一控制器（`setWindowPrivacyMode` 散落 632/777/1452/1557 四处） |
| S-22 | 低 | **未解决** | `vault-store.ets:95-109`（`audit_log` 仍在 `aa_vault`）；`vault-store.ets:122-127`（`clearLocal` → `p.clear()` 连带清除 `audit_log`） | 仍违反 ui-design §5.5/D20「清空本机不删留痕」；无 BackupExtensionAbility |
| S-23 | 低 | **未解决** | `l2-service.ets:257-262`（`disable()` 只删 `l2_state`，不清 `fail_count`/`lock_until`）；`Index.ets:1221-1236`（`clearLocal` 只调 `l2.disable()` + `store.clearLocal()`）；`backup-controller.ets:14,41-52`（`aa_dev_backup` 的 dev L1 key 仍在清空后保留） | 规范 §1「清空本机或成功解锁后复位」仍未做；dev L1 key 保留是为了清空后仍能恢复云端（属 dev 模拟，需在文档说明） |
| S-24 | 低 | **已解决** | `l2-service.ets:152-154, 192-194, 215-217`（`unlock`/`unlockFromBlock`/`unlockWithRecovery` 入口先 `this.dek = null`）；失败分支 `205, 209, 225, 230` 亦清空 | ✓ |
| S-25 | 低 | **未解决** | `Index.ets:741-778`（`lockNow` 清 `l2Pass/l2Pass2/l2NewPass/l2RecoveryInput` 等，但**未清** `fIssuer/fAccount/fSecret/formError`（103-106）与 `l2Error`） | 锁定后在手动添加页仍预填旧密钥明文（状态残留，不渲染于 Gate） |
| S-26 | 低 | **部分** | `Index.ets:566-569`（跳过原因仍为英文码，如 `HOTP`、`ISSUER_TOO_LONG`）；`Index.ets:584`（`无法导入：` + 原始错误码，如 `UNSUPPORTED_7_DIGITS`）；`migration.ts:449-450`（7 位抛 `UNSUPPORTED_7_DIGITS`，无中文「暂不支持 7 位验证码」）；`Index.ets:1546-1553`（恢复码解锁失败仍先直接显示「恢复码错误」，未先查 `getBackoffRemaining()`；`unlockL2` 已有退避文案 1467-1476） | 新增中文文案：启用/解锁失败、口令错误、退避秒数 ✓；错误码→中文映射表仍缺 |
| S-27 | 低 | **未解决** | `Index.ets:155, 557-560, 1403-1406`（`batchSeen: Map<number, number[]>` 无 10 批 / 2000 条上限与淘汰）；`migration.ts` `batchId` 缺省 0 不变；`Index.ets:751` 只在 `lockNow` 清 | 与 review-002 相同；grace>0 切后台不清（S-32 同源） |
| S-28 | 低 | **部分/基本解决** | `Index.ets:645-652`（`if (this.settings.cloudCheckDone) return;` 置位并落盘）；`types.ts:22,26`（新字段）；`vault-store.ets:62`（读取兼容旧值） | 每次解锁弹 24 的缺陷已消除 ✓；但 `Index.ets:1232` 清空本机后立刻置 `cloudCheckDone=true` → 之后空库 + 云端有备份**永不自动下载**（AC-13 偏离，新 S-34）；`cloudL2Pending` 只在首次进入时置位，解锁本地 L2 后不重跑检查 |
| S-29 | 低 | **部分** | `Index.ets:1256-1258`（上传成功回写 `lastBackupAt` ✓）；`backup-controller.ets:88-103`（restore 仍不采纳 payload `vault_id` ✗）；`Index.ets:1127-1132`（备份时间标签） | `vault_id` 采纳缺失正是 B-1 的成因 |
| S-30 | 低 | **已解决（FACE）；并发保护未加** | `Index.ets:334-354`（`chooseAuthTypes()` 仅在 `credentialCount>0 && available(FACE, ATL4)` 时加入 FACE）；`356-384`、`669-682`（降级循环只在 `types` 中找可用级别；FACE 在 `types` 中 ⇒ `available(FACE, ATL4)` 为真 ⇒ ATL4 循环必然命中，降级时不会带 FACE 通过）；`669-701`（`authThen` 仍无 busy 标志/无取消旧实例） | FACE 只在 ATL4 可用时出现 ✓；并发双击可开两个系统认证实例（低） |

### 2.2 其余上轮残留（未变项速览）

| # | 状态 | 证据 |
|---|---|---|
| S-01 / AC-05 | 未解决 | `key-manager.ets:48-54, 64-73` 仍无 `HUKS_TAG_USER_AUTH_TYPE`/`AUTH_ACCESS_TYPE`/`AUTH_TIMEOUT`；`Index.ets:400-413` 仍未取 `res.token`；新增的只是 `module.json5:33` `ACCESS_BIOMETRIC` 权限 |
| S-04 / S-16 | 部分 | 恢复码仍是 L2 页内分支（`Index.ets:1628-1637`）非独立整页；防窥 chip 已在转移页（`Index.ets:1778-1781`，仅 `antiPeepEnabled` 时显示 ✓）；27 仍是 Toast（`Index.ets:877-878`）；Gate 自动认证 + 重新检测已做（`166, 797-798`）；`aboutToDisappear (169-174)` 仍未 `antiPeep.stop()/superPriv.stop()`（I-14 仍在，但 `lockNow:764-765` 会 stop） |
| S-06 / AC-07 | 部分 | 倒计时环已加（`Index.ets:32-88, 843, 993`）；列表 ≤5s 变色（841）；详情大码不变色但环变色（993-999）；错误文案 S-26 |
| S-08 / AC-17,18 | 未解决 | `cloud-transport.ets:63-71` 仍无 expected version / `If-Match` / `VERSION_MISMATCH`；全仓无 `attestKeyItem`/challenge/证书链 |
| S-09 / AC-21 | 未解决 | 无登录/会话/退出；`Index.ets:1316-1318`「退出登录」为占位 Toast；`vault-store.ets:111-120` dev openid 改为独立偏好（`aa_account`），清空本机后仍稳定 ✓（commit `f167dcc`） |
| S-10 / AC-10 | 部分 | 批量导入仍为自绘对话框（`Index.ets:573-575`, `1845-1864`），非 17 独立预览页、无有效条目列表 |
| S-11, S-13 | 部分 | `addItem`（`Index.ets:423-456`）对 issuer/account 仍无 UTF-8 字节长度校验；otpauth 导入（`588-603`）中的 account 未限长（`migration.ts:441-466` 只限 label ≤128 字符与 issuer ≤256 字节） |
| S-12 | 部分 | `EntryAbility.ets:26-37` 全局捕获在；`Index.ets:185-189` 静默转空见 S-20 |
| S-14 | 部分（核心已修） | `migration.ts:229-307`（singular first-wins ✓）、`365-372`（`UNEXPECTED_PARAM` ✓）、`382-404`（`buildMigrationUrisWithStats` 跳过超长/非法并计数 ✓）；但 `Index.ets:1211` 仍调 `buildMigrationUris`（丢弃 `skipped`），转移页 `Index.ets:1790`「共 N 个条目」用的是 `items.length` → 有跳过时计数与画面不符、用户看不到跳过数 |
| S-15 | 部分/基本解决 | 启用确认框 + 「下次上传将覆盖」提示 `Index.ets:1429-1433` ✓；改口令提示「旧云端仍由旧口令保护」`1514` ✓；关闭前真正 `unlock(l2Pass)` 校验 `1528-1532` ✓；「立即上传覆盖」引导未做（仅 Toast） |
| S-17 | 未解决 | `core/password.ts:8-14` 弱口令表仍 32 条（未与恢复码比对） |

## 3. 验收判据 AC-01..AC-30 复评

| ID | 状态 | 证据（HEAD `ead7ff3`） | 说明 |
|---|---|---|---|
| AC-01 | 已实现（附注 S-31） | `Index.ets:1812-1813`（locked → 仅 `gateView`）；`741-778`（清 items/codes/transferUris/singleUri/batchSeen） | 锁定时视图树只有 Gate；但 `dlgOpen` 蒙层无 `!locked` 守卫且 `lockNow` 不清（1845-1864）→ S-31 |
| AC-02 | 已实现 | `Index.ets:334-354` | FACE 需 enrolled + ATL4 可用；PIN 恒在 |
| AC-03 | 已实现 | `Index.ets:400-413`（取消/失败只设 `gateError`）；`types.ts:26`（默认 `graceSeconds:0`）；`EntryAbility.ets:39-45`；`Index.ets:713-722` | ✓ |
| AC-04 | 已实现 | `Index.ets:391-416, 684-697`（`getUserAuthInstance` + `WidgetParam`） | 无自绘认证控件 |
| AC-05 | **未实现** | `key-manager.ets:48-54`；`Index.ets:400-413`（`res.token` 未用） | S-01 |
| AC-06 | 已实现 | `core/totp.ts`；TOTP 47 项通过 | ✓ |
| AC-07 | 部分 | `Index.ets:1067-1102`（6/8、算法、周期）；`234-239` 分组；`841` 列表告警色；`32-88` 倒计时环；`migration.ts:449-450` + `Index.ets:584`（7 位拒绝但提示为英文码） | 仅剩文案（S-26） |
| AC-08 | 已实现 | `key-manager.ets:108-132`；`vault-store.ets:43-48`；`Index.ets:176-178`（boot 空，不依赖登录） | HUKS ACL 缺口归 AC-05 |
| AC-09 | 已实现 | `Index.ets:97`（默认 false）、`744`（锁定复位）、`894-899`（＋菜单开关） | ✓ |
| AC-10 | 部分 | `Index.ets:553-603`（单条直接加、不查重）；`573-575`（批量走对话框预览，非 17 独立页） | S-10 |
| AC-11 | 已实现 | `Index.ets:1009-1031`（仅删除）、`1022-1024` → `476-487`；`1167-1171` → `1221-1236`；无编辑入口、无墓碑字段（`types.ts:3-14`） | ✓ |
| AC-12 | 已实现 | `vault-store.ets:33-48` 只用 `local_dek`；L2 只在备份/设置路径使用 | ✓ |
| AC-13 | 部分 | `cloud-transport.ets:26-82`（单实体桩）；`Index.ets:1344-1359`（不自动上传、已有备份先确认）；`Index.ets:645-667`（首次解锁空库自动恢复）；`1232`（清空后 `cloudCheckDone=true` → 不再自动下载） | 传输为桩；清空后的空库自动下载缺失（S-34） |
| AC-14 | 已实现（主体） | `Index.ets:662-666`（24 数据对照对话框）、`1414-1415`（`restore_overwrite` → 确认 + 系统认证 → `doRestore`）；`backup-controller.ets:100-101`（整库替换不合并） | 无登录事件，触发点为首次解锁 |
| AC-15 | 已实现 | `Index.ets:1354,1358`（覆盖确认）、`1364,1368`（恢复本机/删除云端确认）→ `1412-1417` `authThen` 系统认证；失败不执行（689-693） | 工作区在途改动把它改为 PIN-only（§0.2），合并前需确认 |
| AC-16 | 部分 | `backup-controller.ets:88-103`（先解密校验后 `saveItems`，原子 ✓）；`40-52`（L1 密钥每设备随机 → 跨设备不可用）；`77-85` + `l2-service.ets:152-169` + `vault-store.ets:73-82`（L2 云端块解锁因 AAD 绑定 `vaultId` 失败，B-1）；`Index.ets:1638-1649`（无恢复码入口） | 新设备 L2 恢复不可达 |
| AC-17 | **未实现** | `cloud-transport.ets:63-71` | S-08 |
| AC-18 | **未实现** | 全仓无 `attestKeyItem`/challenge | S-08 |
| AC-19 | 部分 | `Index.ets:1521-1544`（确认 + 当前口令 + 无系统认证 ✓；`disable()` 删本地 state ✓）；`l2-service.ets:131-149` 上传走 L1 ✓；但关闭后现有 L2 云端备份无 UI 入口解锁（1638-1649 需 `cloudL2Pending`）且云端块解锁对新设备失败（B-1） | 「下次覆盖前仍需口令」不可达 |
| AC-20 | 已实现 | `Index.ets:1429-1433`（启用确认含「下次上传将覆盖云端现有备份并标记为 L2」）；`1514`（改口令 Toast）；`1701,1753`（说明文案） | 「立即上传」引导未做，不影响判据 |
| AC-21 | **未实现** | `Index.ets:1316-1318`（退出登录占位 Toast）；无会话 | S-09 |
| AC-22 | **未实现** | 无 BackupExtensionAbility；`vault-store.ets:95-114, 122-127`（留痕在 `aa_vault` 且被清空删除） | S-22 |
| AC-23 | 已实现 | `Index.ets:1798`（核对提示）；`1210-1218`（无预检、无 31 弹窗）；`migration.ts:382-404`（超长条目按 §1.1 跳过） | 跳过计数未展示（S-14 残留） |
| AC-24 | 部分 | `Index.ets:1483-1485`（PIN-only 门槛）；`1760-1807`（无倒计时/无复制/无保存）；`1196-1200, 741-778`（离开/锁定清码）；但 grace>0 时退后台不清（S-32）且 `closeTransfer` 之外的页面切换未清（`page` 只在 closeTransfer 与 lockNow 清） | 默认 grace=0 满足；grace>0 见 S-32 |
| AC-25 | 部分 | `Index.ets:630-637`（解锁首帧 fail-closed ✓）；`1555-1560`（恢复后隐私模式失败不阻断，fail-open）；`1452` 与 `1502-1519`（改口令路径未关隐私模式）；`632/777/1452/1557` 四处直接调用，无页面级矩阵/单一控制器 | S-21/S-33 |
| AC-26 | 部分 | `Index.ets:1628-1637`（L2 内嵌分支非独立整页；按钮非勾选禁用；无复制按钮 ✓）；enable 路径 `1452` 关隐私模式允许截屏 ✓，change 路径不允许 ✗ | S-33 |
| AC-27 | 部分 | `system-security.ets:28-48`（先查开关、订阅、取初始 `getDlpAntiPeepInfo`）；`Index.ets:638-639`（`antiPeep.start` 在 `loadVaultData` 之后 → 首帧未命中）；`1866-1871`（蒙层）；`1778-1781`（chip 仅开启时显示 ✓） | 首帧初始状态仍缺 |
| AC-28 | 已实现 | `Index.ets:877-881`（超级隐私模式禁用扫码 + Toast）；`888-892`（相册可用）；手动输入可用 | 27 为就地提示 |
| AC-29 | 部分 | `Index.ets:489-501, 503-517`（30s 后只查 `hasDataSync()` 即 `clearDataSync()`，**未校验仍是本应用写入**——注释自认受 `READ_PASTEBOARD` 限制，best-effort） | AC 明文要求「前提仍为本应用写入内容」 |
| AC-30 | 部分 | `core/migration.ts`（分层拒绝/跳过；Migration 80 项通过）；无 Google 互扫真机 11 项记录（`IMPLEMENTATION.md:94`「尚未真机验证」）；跳过/错误文案英文码；S-14 残留 | 核心解析达标，真机清单未做 |

统计：已实现 14（01/02/03/04/06/08/09/11/12/14/15/20/23/28）、部分 11（07/10/13/16/19/24/25/26/27/29/30）、未实现 5（05/17/18/21/22）。

## 4. 本轮新发现问题（S-31 起）

| # | 级别 | 位置 | 问题 | 建议 |
|---|---|---|---|---|
| S-31 | **中-高** | `Index.ets:1845-1864`（`if (this.dlgOpen)` 无 `!this.locked` 守卫）；`741-778`（`lockNow` 不清 `dlgOpen`/`dlgAction`） | 对话框打开时退后台/锁定：`lockNow` 后 Gate 之上仍渲染该对话框，其按钮仍可执行 `runDialogAction`——`clear_local`（清空本机，不需任何认证）、`restore_overwrite`/`upload_overwrite`/`delete_cloud`（走 `authThen`）、`import_migration`（`pendingMigration` 仍含明文 secret，`Index.ets:156`）在「锁定」状态下可被触发；`locked` 仅隐含在页面里，对话框是全局层 | `lockNow` 清 `dlgOpen=false, dlgAction='', pendingMigration=[]`；渲染条件加 `!this.locked` |
| S-32 | 中 | `Index.ets:713-739`（`onLockSignal` 在 grace>0 时仅排定时器不清理内存态） | `onLockSignal` 退后台在 grace>0 时不再 `lockNow` → 转移二维码（`transferUris`）与 `showCodes`、`batchSeen`、`singleUri` 跨后台保留，回前台在 grace 内仍可看到；D14/D23 要求「切后台即清/锁定、退后台复位」 | 在 `onLockSignal`（不论 grace）先清 `transferUris/transferIdx/singleUri/batchSeen/showCodes/pendingMigration`，grace 仅决定是否 `locked` |
| S-33 | 低 | `Index.ets:1502-1519`（`changeL2Pass` 后设 `l2Recovery`）与 `1628-1637`（恢复码页）；对比 `1452`（enable 路径） | 改口令后的新恢复码页未关闭窗口隐私模式 → 不能按设计截屏，与 enable 路径/AC-26 不一致 | 展示恢复码前统一 `setPrivacyMode(false)`，离开经 `ackRecovery` 恢复 |
| S-34 | 低-中 | `Index.ets:1232`（`clearLocal` 置 `cloudCheckDone=true` 并落盘） | 清空本机后（空库、dev openid 稳定、云端有备份）首次解锁不再触发自动下载，D10/AC-13「空库自动下载」路径在清空场景失效；用户只能手动恢复 | 清空本机时把 `cloudCheckDone=false`（清空是「新设备」语义），或仅在真正登录事件上置位 |
| S-35 | 低 | `Index.ets:1638-1649` / `1562-1584` | `unlockCloudL2` 在退避期/解密失败时统一显示「口令错误」（`1568-1569`）；且未区分 `UNEXPECTED`/AAD 失败 | 先查 `getBackoffRemaining()` 显示剩余秒（与 `unlockL2` 一致），解密失败也按统一「口令错误」但记录 hilog 原因 |
| S-36 | 低 | `tools/tests/test-migration.mjs:96-101` | 新增「first version wins」用例断言的是 `d2.batchSize`（field 3 只出现一次），并未断言重复的 `version`（field 2 取首还是取末）→ 用例空过，无法证明 S-14 的 first-wins 修复 | 改为构造重复 field 2 后断言 `d2.version`（导出 `decodeMigrationPayload` 的 version 字段），或断言含重复 field 的 algorithm/digits |
| S-37 | 低 | `Index.ets:1790`（`共 ` + items.length + ` 个条目`）与 `1211`（丢弃 `skipped`） | 有超长条目被跳过时，转移页显示的总数与实际二维码内条目数不一致，且用户不知有跳过 | 改用 `buildMigrationUrisWithStats` 并在转移页显示 `已跳过 N 个` |
| S-38 | 低 | `Index.ets:1412-1417`（`authThen(this.chooseAuthTypes(), …)`） | `authThen` 无 busy 保护（双击可开两个系统认证实例），且失败回调不区分取消 | 加 `authBusy` 标志（低） |
| S-39 | 低 | `Index.ets:1452`（`enableL2` 中 `setPrivacyMode(false)` 未 await/未检查） | 与 AC-25 的「单一控制器」不符：`setWindowPrivacyMode` 四处直接调用、无引用计数；目前功能上可工作 | 引入 `PrivacyModeController`（引用计数 + 串行队列），统一 await/失败处理 |

### info

- **I-18** `app/IMPLEMENTATION.md:43` 仍写「核心纯逻辑 **150** 项 Node 测试通过」，实测 154 项（commit `ead7ff3` 标题已写 154）；纯文档陈旧，非矛盾。
- **I-19** `IMPLEMENTATION.md:20` 仍写「版本号、冲突 409」，桩里只有 `BACKUP_EXISTS`（无 409 `VERSION_MISMATCH`），延续 review-002 I-10。
- **I-20** 构建 164 条 `ArkTS:WARN`（`showToast` 弃用、「Function may throw exceptions」等）+ 1 条 unsigned 告警，较上轮 167 条略降，无新增失败类型。
- **I-21** `app/IMPLEMENTATION.md:61` 把「新设备用云端容器 l2 块解锁恢复」记为已补齐」（→ B-1）、`64`「隐私模式失败 fail-closed」（→ B-2）；修正措辞或修正代码任一即可解除 blocking。
- **I-22** `Index.ets:402-407`：系统认证 SUCCESS 后先把 `locked=false`、`page='vault'`、启动计时器，再在 `onUnlocked()` 里 `await setPrivacyMode(true)`；此时 `items` 仍为空，不渲敏感情报，但「先离开 Gate 后开隐私模式」的次序使 `setPrivacyMode` 失败时会出现一次「Vault → 回 Gate」闪烁；建议把 `locked=false` 延后到隐私模式与 `loadVaultData` 成功之后。
- **I-23** 真机记录（`IMPLEMENTATION.md:73-95`）声称清空后恢复成功，该链路在 L1 tier 下成立；L2 云端块解锁在新设备上的失败（B-1）未被真机覆盖。
- **I-24** 仍无 `@anchor.test`/`@anchor.idk` 标注（scanner 73 条 `missing-anchor`，2 文件）；设备端无自动化测试。

## 5. 分级汇总

### 5.1 blocking（2 条，均为「声称与实现矛盾」类）

| # | 声称（文件:行） | 实现（文件:行） | 结论 |
|---|---|---|---|
| **B-1** | `app/IMPLEMENTATION.md:61`「L2：`unlockFromBlock`/`adoptBlock`（新设备用云端容器 l2 块解锁恢复）」已补齐 | `l2-service.ets:157,159` 用本地 `this.vaultId` 派生 AAD；`l2-service.ets:138-139` 块的 AAD 绑定生成时的 `vaultId`；`vault-store.ets:73-82` 新设备/清空后 `vault_id` 为新 UUID；`Index.ets:190,194` 以本地 `vaultId` 构造 L2Service；`backup-controller.ets:88-103` restore 不采纳 payload `vault_id`（backup-protocol §4.3 要求采纳） | 新设备首次云端 L2 解锁必然 GCM 失败并计一次失败退避，UI 显示「口令错误」→ 声称与实现矛盾；同时 AC-16/AC-19 不达 |
| **B-2** | `app/IMPLEMENTATION.md:64`「隐私模式失败 fail-closed；恢复码展示临时允许截屏（await 成功才恢复）」 | `Index.ets:1555-1560` `ackRecovery`：`setPrivacyMode(true)` 失败只 Toast，仍 `page='settings'`（fail-open）；`1502-1519` `changeL2Pass` 展示新恢复码前不关隐私模式（`1452` 只在 enable 路径关） | 声称与实现矛盾（局部的 fail-open 路径；恢复码页截屏在改口令路径不成立） |

解除方式（任一）：修代码（AAD 改用/先采纳容器 `vault_id`；`ackRecovery` 失败回锁；改口令路径也关隐私模式），或把 `IMPLEMENTATION.md` 两处措辞收窄为实际行为。测试与编译门禁本身为绿。

### 5.2 should-fix（不阻塞，按优先）

- **高**：S-18 残留（B-1 的代码侧：容器 `vault_id` 采纳 + 块解锁 + 恢复码云端解锁 + 关闭 L2 后的入口）、S-01/AC-05（HUKS 用户认证访问控制 + authToken）、S-31（锁定后对话框可操作）、S-20 残留（读失败以空库可编辑进入 / L2 读失败可被覆盖）。
- **中**：S-21 残留（fail-open）、S-32（grace>0 后台不清转移码/显示码）、S-34（清空后不自动下载）、S-33、S-27/S-10、S-08（CAS/证明/L1 密钥）、S-09/AC-21 登录会话、S-22/S-23、S-26、S-25、S-13、S-15 残留（立即上传引导）、S-24(已修)/S-30 并发。
- **低**：S-14 残留（S-37）、S-17、S-29 残留、S-35、S-36、S-38、S-39、I-18/I-19。

### 5.3 验证副作用与逆（§9.8）

- 本轮只做了只读检查 + `.tmp/judge003-*.log`、`.tmp/judge003-head.txt`、`.tmp/judge003-gitstatus.txt` 落盘；`tools/run-core-tests.sh` 重建 `.tmp/coretest`（可删）。
- `hvigorw clean` 删除了 `app/entry/build/`，随后 `assembleHap` 重新生成（HAP 23:59 生成 651242 B）；`build/` 为可再生构建产物，逆 = 重新 clean + `assembleHap`。审查期间该 HAP 被并行构建再次覆盖（00:01，651944 B）。
- 未修改任何 `app/` 源码、任何 status、`.artifacts/index.yaml`。

## 6. 推荐状态

**保持 `draft`。**

- 机械门禁：测试 154/154 通过、clean 构建通过；但存在 2 条「声称与实现矛盾」类 blocking（B-1、B-2），按 anchor.judge 分级不得在未解除前建议 `candidate`。
- 30 条 AC 中 11 条部分、5 条未实现（AC-05 / AC-17 / AC-18 / AC-21 / AC-22）。其中 AC-05（HUKS 用户认证访问控制 + authToken 喂 HUKS）是产品安全约束「每次进入必须认证 + PIN 保底」的实现根基，仍是 review-001 起就挂着的最高优先级缺口。
- 本轮相对上轮的真实进步：S-14（核心 + 测试）、S-15（启用确认/关闭校验口令/改口令提示）、S-19、S-24、迁移/UI 大规模对齐、空库自动恢复与「只查一次」、读取失败不再静默降级 L1、`lastBackupAt` 回写、TextInput `$$` 双向绑定、设备端部分真机记录。
- **建议转 `candidate` 的前提**（建议全部满足后再提一轮审查）：
  1. 解除 B-1：`restore()`/`unlockL2FromCloud()` 以容器 `vault_id` 派生 AAD 并采纳 payload `vault_id`（或把 `L2Service.vaultId` 作为参数传入块解锁）；补恢复码云端解锁；补关闭 L2 后的云 L2 解锁入口。
  2. 解除 B-2：`ackRecovery` 失败时回锁/不渲染；改口令路径与 enable 路径一致地处理恢复码页隐私模式；或收窄 `IMPLEMENTATION.md:61,64` 措辞。
  3. 关闭 S-31（锁定清对话框/待导入明文）、S-32（退后台清转移码与显示码）、S-20 残留（读失败阻断写入）、S-34。
  4. 至少明确记录 AC-05（HUKS ACL）与 AC-17/18/21/22 的处置（实现或显式接受为交付债务并在文档写明），并补 `@anchor.test`/`@anchor.idk`。
- `confirmed` 仅由宿主人类授予；本意见不含任何状态修改动作。

## 7. 复现命令

```bash
cd /home/Black/work/Anchorlaw-Authenticator
git rev-parse HEAD                      # ead7ff3786329a9d1b52ac4395b851e12d8b42bc
git status --short
bash tools/run-core-tests.sh            # 17+80+10+47 = 154 passed, 0 failed, exit 0
cd app && /home/Black/Applications/harmonyos-clt/command-line-tools/bin/hvigorw clean --no-daemon \
  && /home/Black/Applications/harmonyos-clt/command-line-tools/bin/hvigorw assembleHap \
     --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
# BUILD SUCCESSFUL; entry-default-unsigned.hap (651242 B, 23:59 本次 clean 构建)
```

关键核查（可直接复跑）：

```bash
grep -n "verifierAad(this.vaultId)\|wrappedDekAad(this.vaultId" app/entry/src/main/ets/service/l2-service.ets   # 152-169：块解锁绑本地 vaultId
grep -n "getOrCreateVaultId" app/entry/src/main/ets/service/vault-store.ets                                     # 73-82：新设备新 UUID
grep -n "vault_id" app/entry/src/main/ets/service/backup-controller.ets                                         # 无采纳 payload.vault_id
grep -n "dlgOpen" app/entry/src/main/ets/pages/Index.ets                                                        # lockNow 不重置；1845 无 !locked
```
