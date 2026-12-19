# 审查意见 review-002 — UI 规范 v0.2 / 备份协议 v0.1 / 迁移格式 v0.1

- 审查角色：隔离 Judge（anchor.judge），只出意见，不改任何产物 status
- 日期：2026-12-19
- 审查对象（`.artifacts` 交付快照）：
  1. `.artifacts/ui-design/ui-design-v0.2.md`（含 D1–D45、§5 页面规范、§7 UI-AC）
  2. `.artifacts/impl-spec/backup-protocol-v0.1.md`
  3. `.artifacts/impl-spec/migration-format-v0.1.md`
- 对照基线：`harmony-2fa-authenticator-design.md`、`harmony-2fa-authenticator-design-v0.2.md`（系统设计 v0.2，D1–D45 同步版）、`.investigations/ui-design-alignment/security-review-001.md`、`.investigations/ui-design-alignment/gap-check-001.md`、`design/README.md`、`design/build_ui.py`、`design/scripts/screens.json`

## 0. 三源核对与方法

| 源 | 结果 |
|---|---|
| `.artifacts` 快照 | 三份文档 status 均为 `draft`（ui-design-v0.2.md:4、backup-protocol-v0.1.md:4、migration-format-v0.1.md:4）；`.artifacts/index.yaml` 已有三者条目（`impl-spec:backup-protocol-v0.1`、`impl-spec:migration-format-v0.1`、`ui-design:ui-design-v0.2`） |
| git HEAD + 工作区 | `git status --short` 为空（工作区干净）；HEAD `6937b46` "docs: system design v0.2 synced with decisions D1-D45；mark v0.1 superseded"；最近两个提交与本轮三份文档对应 |
| 验证/审查记录 | `gap-check-001.md` §E/§F/§G/§H/§I/§J/§K、`security-review-001.md` §3–§6、`harmonyos-security-capabilities.md`；无 regression 类记录 |
| 画板实测 | `design/scripts/screens.json` 解析得 **42 个**唯一画板名（`01_Gate` … `48_ImportFailed`）；`design/exports/` 41 张单页 PNG + `00_Overview.png`；源文件 `design/figcraft/Anchorlaw-Authenticator-v0.23.figcraft`；`design/README.md:1,9` 自述 v0.23 / 42 画板 |
| 协议健康 | `.venv/bin/python -m anchorlaw report .`：噪声卡 0；scanner 73 条（72 warning `missing-anchor` + 1 info，均在 `design/build_ui.py` 等设计生成代码），ERR=0；`anchorlaw_scanner check .` 同上。设计生成器不在本轮三份规范范围内，仅登记 |
| 副作用 | 本轮审查只写本文件；未修改任何产物、未改 status、未重建索引、未改设计源文件 |

**分级口径（本审查的机械判据映射）**：本轮对象是技术文档。`blocking` = 规范文本与已定决策（D1–D45 / 系统设计 v0.2）或规范之间在**规范性行为**上直接矛盾、或同一条款自相矛盾，照此实现必然分叉；`should-fix` = 安全缺口、边界未定义、精度问题，记录处置去向即可，不阻塞；`info` = 观察/过期描述/索引问题。`confirmed` 只能由宿主人类授予，本意见只给推荐状态。

## 1. 结论摘要

- **推荐状态：三份全部保持 `draft`**；不建议现在升 `candidate`。blocking 共 8 项（B1–B8），其中 7 项是文本层直接矛盾（改文案即可），1 项（B8）是密钥层次的定义性缺口，需重写 §1 密钥表与本地流程。
- UI 规范 v0.2 的决策记录（D1–D45）本身自洽度较高，问题集中在**正文/画板映射/AC 未随 D39–D44 清理**（tier 残留、42 系统认证、AC-26 不兼容预检、D44 与迁移预览冲突、D29 例外未进入窗口隐私矩阵）。
- 备份协议 v0.1 的威胁模型基本对齐，缺口在：§0 概括与 §4 流程/决策矛盾；关闭 L2 多加系统认证；密钥证明 challenge 未绑定请求；覆盖写缺少版本前置条件；AAD 无字段域分离、KDF 参数未认证；本地 DEK 依赖登录。
- 迁移格式 v0.1 的字段与分批基本对齐 Google 事实标准；缺口在解析边界（"越界拒绝"与"超限跳过"冲突、batch 状态无上限）、单条 otpauth 的周期/位数边界、与 UI 侧 D24/D44 的冲突。

## 2. Blocking（必须处置后再评 candidate）

| # | 位置 | 问题（原文/证据） | 与什么矛盾 | 处置建议 |
|---|---|---|---|---|
| B1 | ui-design-v0.2.md:190,193 | §5.2 仍写「`status=1（墓碑）不显示`」「`tier=2 且 L2 未解锁：码区显示锁定占位，点击提口令`」 | D39（第 65 行：L2 只加密云端备份、本地看码不受 L2 影响）；D7；D34；同文 §5.3:200「V1 无墓碑」；backup-protocol-v0.1.md:54「不再有 `tier` / `status` / `rev`」 | 删除这两条；改为「无 tier 字段，全部条目本地直接可见；删除即删除、无墓碑」；同时清除 §5.2 其他 tier/status 表述 |
| B2 | ui-design-v0.2.md:126 | §3 画板映射 `42_ClearLocalConfirm \| 清空本机数据确认 + 系统身份验证` | D42（第 60 行：本机操作仅二次确认，不做系统认证）；UI-AC-29（第 292 行）；画板 42 实际文案（`screens.json`：仅「取消/清空」，无认证） | 改为「清空本机数据确认（仅二次确认，无系统认证）」；核对其余画板映射行与 D40/D41/D42 一致 |
| B3 | ui-design-v0.2.md:251,278 | §5.10「`setWindowPrivacyMode` 成功后才渲染二维码/敏感页」，§5.10 敏感页含「恢复码」；UI-AC-06「敏感页 setWindowPrivacyMode(true) 成功后才渲染」，无例外 | D29（第 66 行：恢复码展示页允许截屏、不启用窗口隐私模式）；§5.6:223 同句；`security-review-001.md:62` 已写「例外：恢复码」 | 在 §5.10 与 UI-AC-06 显式排除 `10_RecoveryCode`（D29），并**另立窗口隐私模式页面矩阵**（见 S13）；AC-06 改为「除 10_RecoveryCode 外」 |
| B4 | ui-design-v0.2.md:238,299 | §5.8「生成前：…兼容性检查（非 30 秒周期条目 → 31 列出，取消/跳过并继续）」；UI-AC-26「生成迁移码前列出非 30 秒条目，可跳过或取消」 | gap-check-001.md:97「D24 改：删除 31_TransferIncompatible 弹窗，改为二维码页提示」；migration-format-v0.1.md:18「不预先剔除不兼容条目、不弹不兼容窗（已定 D24）」；实际画板无 31；变更记录第 320 行称「删除 31/39」 | 删除 §5.8 的兼容性检查与 31 引用；UI-AC-26 改为「生成页显示核对提示；不预检、不阻断、不剔除条目」；migration-format §1.1 的 period 说明保留 |
| B5 | ui-design-v0.2.md:62 | D44「扫码结果不单独确认预览：直接添加」 | migration-format-v0.1.md:63（§1.2.5「17 预览…用户确认后才写入」）；ui-design §5.8:241「扫描 → 17 预览 → 确认导入」；§5.4:208（单条直接添加、migration 走 17 预览）；UI-AC-19:291；系统设计 v0.2:111「→ 17 预览 → 确认写入」 | 把 D44 限定为单条 `otpauth://`：「单条扫码直接添加；批量 `otpauth-migration://` 仍走 17 预览确认。不查重、不做重复确认」；保持其余 D44 语义 |
| B6 | backup-protocol-v0.1.md:18 | §0 原则「上传/下载/删除云端备份 = 二次确认 + 系统认证（PIN 或生物识别…）」 | D10（第 32 行：空库 + 已登录自动下载，无确认）；D40（第 59 行：仅删除云端备份、用云端覆盖本机、覆盖上传云端备份需系统认证）；同文 §4.2:94（仅 `exists=true` 才 13 确认+认证）、§4.3:100（自动下载直接进行） | §0 改写为：「覆盖上传 / 手动用云端覆盖本机 / 删除云端备份 = 二次确认 + 系统认证；首次上传（云端无备份）无系统认证；空库自动下载按 D10 无确认；仅留痕不进业务备份」 |
| B7 | backup-protocol-v0.1.md:108 | §4.4「关闭：29 确认（系统认证）→ 输入当前口令」 | D40（三朵云操作清单不含关闭 L2）；ui-design §5.6:218（关闭 L2：29 确认 → 输入当前口令，无系统认证）；画板 29 文案（仅「关闭前需输入当前口令」，无认证）；backup §0 也未列关闭 | 二选一并保证单一事实源：推荐照 UI/D40 删除「系统认证」，只保留确认框 + 当前口令；若人类要加认证，则同步改 D40、§5.6、UI-AC-29、画板 29 与 §4.4 |
| B8 | backup-protocol-v0.1.md:27,28,89 | §1 密钥表：`vault_dek`「32 字节随机；**首次 L1 登录时服务端生成**」且用途是「**本机条目加密**；L1 云备份加密」；§4.1.2「首次账号：服务端 KMS 生成 `vault_dek`…下发客户端」 | 离线 0 依赖网络（AGENTS 设计约束 4）；D27（退出登录本机条目照常可用、退出只清云端会话）；§4.3:102（恢复后「写入本地」，未定义本地重新加密）；系统设计 v0.2:11（TOTP 离线可用）——全新安装、未登录时也要能添加条目并加密落盘，此时服务端密钥不存在 | 拆开两把密钥并重写 §1/§4：`local_dek`（vault 初始化时设备随机 32B，仅由 HUKS `vault_key` 包裹，本地条目加密；退出登录保留、清空本机才删）；`backup_dek_L1`（服务端 KMS 按 openid 生成/托管，仅用于 L1 云备份 body）；两者关系（是否由 local_dek 包裹 L1 密钥、恢复时如何重新落地）与恢复流程写入本地的一段一并定义；`vault_id` 生命周期同步 |

## 3. Should-fix（不阻塞，记录处置去向）

| # | 位置 | 问题 | 处置建议 |
|---|---|---|---|
| S1 | backup-protocol-v0.1.md:65-71,77-81 | **AAD 绑定不足 / 无域分离**：body、wrapped_dek、recovery_wrapped、verifier 共用 `anchorlaw-auth\|backup\|v2\|<tier>\|<vault_id>\|…\|l2-dek`（AAD 未区分字段）；`l2.kdf`/`recovery_kdf` 的 id/salt/iter 不在 AAD，可被替换造成 DoS/参数降级；`verifier` 用哪把密钥加密、明文 `H2FA-VERIFY` 如何验未写；`format`/`openid` 未入 AAD | 每字段独立 AAD 标签：body `…\|body`、wrapped_dek `…\|l2-dek\|<kdf_id>\|<salt>\|<iter>`、recovery_wrapped `…\|l2-recovery\|<kdf_id>\|<salt>\|<iter>`、verifier `…\|l2-verifier` 并明示 KEK 加密、验证明文等于 `H2FA-VERIFY`；建议 AAD 追加 `openid` 与 `format`（恢复总是在登录态） |
| S2 | backup-protocol-v0.1.md:28,81 | **nonce 复用边界未定义**：`L2_DEK`/`backup_dek` 跨多次上传、跨设备（恢复后再上传）长期使用随机 96-bit nonce，未写每密钥加密次数上限 | 每次上传用 HKDF-SHA256 从 DEK 派生 per-upload 子密钥（随机 16B salt 写入容器/AAD）或 XChaCha20-Poly1305；至少写明同密钥随机 nonce ≤2^32 次、重试必须复用原密文而非重新用同 nonce、禁止回滚重放旧 body（配合 S4 版本号） |
| S3 | backup-protocol-v0.1.md:95-96,125,131-134 | **密钥证明防重放/绑定不足**：challenge「16–66B Base64、120s、一次性」，但未要求绑定 session/openid/操作类型/请求内容；签名对象只写「按 SDK 示例」；`/v1/attest/challenge` 是否要求登录未写 | challenge 固定 32B 随机；服务端存储键为 `(session_id, openid, operation, request_hash)`，TTL 120s，用一次即删；签名覆盖 `challenge \|\| method \|\| path \|\| SHA-256(body)`；服务端校验链到华为根 CA、app id、HUKS 部件、密钥用途、有效期/吊销；challenge 端点要求会话认证；错误统一 403 `ATTESTATION_FAILED` |
| S4 | backup-protocol-v0.1.md:96,123,150 | **覆盖写并发丢更新**：`GET meta` → 用户确认 → `PUT X-Overwrite: true`，期间他人写入会被静默覆盖；用例 11 的「并发覆盖 → 409」只对 `overwrite=false` 成立；`meta` 响应不含版本号 | `meta` 返回 `version`（或 ETag）；覆盖写必须带 `If-Match: <version>`（`X-Overwrite: true` 不能单独授权覆盖）；版本不符 → `409 VERSION_MISMATCH`；客户端刷新 meta 重新确认；用例 11 改为「版本不符 409，无改动」 |
| S5 | backup-protocol-v0.1.md:33,35,69,70; ui-design §5.6:220 | **口令/恢复码派生细节不足**：未写口令 UTF-8/NFKC 归一化、最大长度；salt 是否每次改口令/换恢复码都重生成；弱口令黑名单无清单；恢复码输入是否大小写不敏感；退避阈值与持久化未定义 | 写明：UTF-8 + NFKC、长度 10–128 字符；每次修改口令/重生成恢复码都换新 16B salt；黑名单至少含全同字符、连续/重复键盘序列、Top-1000 常见口令；恢复码 32 hex（case-insensitive，去空格/连字符）；退避：连续失败 5 次起 30s，逐次翻倍上限 5min，计数落盘跨重启、清本机复位 |
| S6 | backup-protocol-v0.1.md:108; ui-design §5.6:218 | **关闭 L2 后的遗留**：云端原有 L2 备份仍存在，但本地恢复码已作废；若用户此后丢失口令，旧备份永久不可恢复；关闭后没有「立即以 L1 重传」的强制/引导 | 关闭流程增加：提示「云端现有 L2 备份仍受旧口令保护」→ 提供「立即上传为 L1（覆盖云端）」并走 13 确认；未重传前保留提示；把「恢复码作废」与「写入本地」的时机写清 |
| S7 | backup-protocol-v0.1.md:28 | **L2 包裹态本地存哪里未定义**：`L2_DEK` 本地不长期明文存，但 salt / wrapped_dek / recovery_wrapped 在首次上传前（未登录启用 L2）存于何处、在锁屏/退出后是否保留、清空本机是否清除未写 | 定义本地 `l2_state`（仅 wrapped 态 + kdf 参数，无明文 DEK）：启用时写入本地安全存储；会话内明文 L2_DEK 只存内存；关闭 L2/清空本机删除；恢复/第一次上传后与云端容器一致 |
| S8 | backup-protocol-v0.1.md:106 | **启用 L2 时云端仍为 L1**：启用 L2 后若不上传，云端遗留的 L1 备份仍服务端可解密，用户以为已加密 | 启用完成页提供「立即上传（覆盖云端）」并走 13 确认；或明确告知「下次上传前云端仍是 L1」 |
| S9 | backup-protocol-v0.1.md:102 | **恢复写入本地未定义重新加密与原子性**：解出 payload 后如何写本地、用哪把密钥、失败回滚未写 | 全量解密+校验通过后再写；以 `local_dek`（见 B8）重新加密写入；失败不触碰现有数据（UI-AC-14 同口径）；替换是事务性（临时库→原子替换）；恢复后更新 `vault_id`/`last_backup_at` 的规则写明 |
| S10 | migration-format-v0.1.md:55,61 | **解析边界自相矛盾**：§1.2.2「字段越界一律拒绝」vs §1.2.4「issuer/name 超限**跳过**」；`batch_size` 无上限；未写 varint 长度上限、字段号 0、groups、长度前缀上限 | 分层写死：容器级畸形（base64/URI/protobuf 结构/version/batch_index 越界）→ 整码拒绝（48_ImportFailed）；条目级字段越界（name/issuer/secret 长度、未知枚举）→ 跳过并计数。上限示例：解码后 ≤64 KiB 且先按输入长度前置检查、`batch_size` 1–1000、单码条目 ≤2000、secret 1–64B、issuer ≤64B UTF-8、name ≤128B UTF-8、varint ≤10B、字段号 >0、wire type 仅 0/1/2/5 |
| S11 | migration-format-v0.1.md:67 | **批次暂存无生命周期**：只写「按 batch_id 归并」「去重**或**提示已导入」，未定上限/TTL/清理/是否落盘，且"或"造成实现二义 | 暂存仅内存（含 secret 的中间态绝不落盘/日志）；上限（如 ≤10 个 batch_id 或 ≤2000 条）与超限处置；清空本机/退出账号/锁屏/应用重启即清；重复 `(batch_id, batch_index)` 规则固定为「忽略并提示已导入」；禁止把批次状态写入 v1 备份 |
| S12 | migration-format-v0.1.md:70-72; ui-design §5.4:205-206,208 | **单条 otpauth 边界未写**，且其 UI 归属矛盾：migration §0:17 称「用 P1 画板，本轮不实现 UI」，ui-design §5.4 却把 `otpauth://` 单条直接添加列为 V1 行为 | 补解析规则：host 仅 `totp`（`hotp` 拒绝并提示）；digits 仅 6/8（7 → 「暂不支持 7 位验证码」）；period 为 15–120 整数（越界拒绝）；issuer 参数优先于 label 前缀、label 百分号解码、拒绝重复 query 参数、Base32 严格解码、长度上限同 S10；`OtpAuthUri` 与 `MigrationPayload` 共用条目校验函数；明确单条 otpauth 的 UI 是否本轮实现（D12 说走二维码，§0 说本轮不做 → 二选一） |
| S13 | ui-design-v0.2.md:248-251,278; security-review-001.md:40-52 | **截屏/防窥页面矩阵缺失**：未逐页列出哪些页面启用 `setWindowPrivacyMode`、何时开关；列表显示码开/关切换未写；security-review §4.1 的「异步开关互相覆盖 → 用引用计数/串行控制器」未进入规范；未写 anti-peep 初始态要先取再渲染、`on()` 订阅/`off()` 释放；口令输入半模态（21/30/36）是否防窥未列；D29 恢复码页例外未成矩阵 | 增加「页面 × 窗口隐私模式 × dlpAntiPeep × 清除时机」矩阵（至少 02/04/06/09/16/21/30/36/10），单窗口、引用计数控制器、`await setWindowPrivacyMode(true)` 成功才渲染、失败不渲染并报错；离开/切后台/锁屏清码并恢复；恢复码页（10）仅防窥、禁截屏开启；补 UI-AC |
| S14 | design/screens.json 画板 10；ui-design §5.6:223 | **恢复码页「复制恢复码」按钮不在规范中**，且复制后的剪贴板清理未定义（D17 只覆盖 TOTP 码 30 秒清空） | 明确：删除复制按钮，或与 D17 同规则（写剪贴板后 30 秒 `clearDataSync()`，先校验仍是本应用写入）；同步写入 §5.6 与 UI-AC（含 D29 的截图允许断言） |
| S15 | security-review-001.md:96 vs D27（ui-design:49） | 旧审查「退出登录 → 清除本地 DEK（沿用原设计）」与 D27「退出只清云端会话/内存副本，本机条目照常可用」冲突；backup 协议未写退出语义 | 在 security-review-001 §5.6 标注「已被 D27 取代：退出不清本地 DEK」；backup §4 补「退出 = 清 session/openid token，保留 HUKS 包裹的 local_dek；换 openid 上传按 D27 二次确认」 |
| S16 | backup-protocol-v0.1.md:127 | **错误码/版本兼容不完整**：无 400、409 版本冲突、422 细分（不支持版本/未知格式/字段非法）、会话过期续期、challenge 过期；未写旧客户端遇到新格式的行为与最低版本策略 | 错误码表补：`400 BAD_REQUEST`、`401 UNAUTHENTICATED (session_expired)`、`403 ATTESTATION_FAILED`、`409 BACKUP_EXISTS / VERSION_MISMATCH`、`413`、`422 INVALID_CONTAINER / UNSUPPORTED_FORMAT`、`429 RATE_LIMITED (retry_after)`、`503`；`retryable` 语义；格式只增不改，未知 format 一律拒绝且不改本地数据；客户端版本 < 服务端最低版本 → 提示升级 |
| S17 | backup-protocol-v0.1.md:118-127 | **API 边界未写**：`session/exchange` 授权码一次性/防重放；会话续期端点；登出/撤销端点；`GET meta` 需鉴权；PUT/DELETE 幂等键；`vault_dek_wrapped_to_device?` 字段含义不明；上传前是否校验容器格式与大小在解密前完成 | 增补端点与语义：`POST /v1/session/refresh`、`POST /v1/session/logout`（服务端撤销）；`Idempotency-Key` 用于 PUT/DELETE；challenge 端点需会话；exchange 的 authCode 一次性、绑定 PKCE/state；字段 `vault_dek_wrapped_to_device?` 删除或定义 |
| S18 | backup-protocol-v0.1.md:123 | 覆盖上传与首次上传的请求头语义（`X-Overwrite`）与 S4 的版本条件冲突 | 统一为：首次写 `If-None-Match: *`；覆盖切 `If-Match: <version>` + 显式 overwrite 意图；删除 `X-Overwrite` 或保留为审计字段 |
| S19 | ui-design-v0.2.md §7 | **AC 覆盖缺口**：无 AC 断言「D43 无编辑入口/无编辑页」「D44 重复条目允许存在且不弹确认」「D39 本地看码不依赖 L2 口令」「D29 恢复码页可截屏且仅此页」「迁移码生成页无预检、页内提示」 | 补 UI-AC-30 起：D43、D44、D39 本地路径、D29 例外、D24 页内提示；确保每条已定决策至少一条可测 AC |
| S20 | `.artifacts/` | 未发现独立 acceptance-criteria artifact（judge 清单 #7）；三份文档内嵌 UI-AC/验收用例可作候选输入 | stage 1 输入契约应单独落盘判据文件并在 index 登记，避免 AC 散落在规范正文里被误改 |

## 4. Info（记录/观察）

| # | 观察 |
|---|---|
| I1 | UI 规范元数据过期：frontmatter:9 与 §3:86 写「v0.13，34 画板」、源文件 `…-v0.13.figcraft`；实际 42 画板、`Anchorlaw-Authenticator-v0.23.figcraft`、`design/README.md:1,9`；§3 表 43 行/42 唯一（`44_ItemMore` 重复，125/128 两行）；§3.1:139 导航仍有 `ItemEdit(B3 待补图)`（D43 已定不编辑）、:142 仍有 `Transfer(15/16/17/31)`（31 已删）；变更记录停在 v0.2.4，未列 v0.23 与 D43–D45 |
| I2 | §8:305「恢复码功能是否保留（讨论中：建议保留）」与 D29/D39/D8 已把恢复码定为 L2 必需机制矛盾；§8:306 的 B3 条目编辑页、B4 重复确认、B5 扫码结果确认与 D43/D44 已决相反 → 建议按 D43/D44 清理（可作为 S19 的一部分） |
| I3 | `.artifacts/index.yaml` 路径问题：`ui-design:judge-review-001` 指向 `../.investigations/ui-design-alignment/review-001.md`，该文件不存在；所有 mockup 条目 `path: '../../design/README.md'` 从 `.artifacts/` 解析到工作区外（应为 `../design/README.md`）；`design:system-design-v0.2` 的 `../../harmony-2fa-authenticator-design-v0.2.md` 同理应为 `../…`。索引为 Lead 单写，此处仅登记 |
| I4 | `gap-check-001.md` §E/§I（C19「关闭 L2 → 全部高敏降级 tier=1」）与 §H（D39 取消高敏）为历史记录、已被 D39 取代；`security-review-001.md:111`「含 7 位码 / 非 30 秒周期条目在生成前提示不能进入迁移码」与 D24 现口径相反；`security-review-001.md:32` 仍把「7 位/非 30 秒提示不支持」列入导入对策。历史文档保留即可，但后续实现规范引用时须标注「已被 D24/D39 取代」 |
| I5 | 备份协议 §1 `vault_id`「首次初始化随机 UUID」只写「本地」存储；容器与密文带有 `vault_id`，恢复覆盖后本地 `vault_id` 是否采用云端值未写（并入 B8/S9 处理） |
| I6 | 备份协议 §3 `meta` 暴露 `item_count`/`updated_at`/`device_id` 给服务端——已声明为非敏感，可接受；建议隐私政策同步披露 |
| I7 | migration-format §1.1:50「9 位以上的加密凭据无需处理」语义不明，建议删除或改写为「超过 8 位/未知类型条目不导出」的明确规则 |
| I8 | UI 规范 §7 AC 编号顺序为 …UI-AC-29 插在 UI-AC-20 之前（291–292 行），仅可读性问题 |
| I9 | `design/build_ui.py` 仅设计生成器；scanner 72 warning `missing-anchor` + 1 info（`anchorlaw report` 诊断 PASS/0 findings 与 scanner 73 findings 的口径差为「防御性模式 0 vs 缺 anchor 标注」），非本轮三份规范的对象，不构成 blocking；实现阶段需按 AGENTS 铁律补 anchor |
| I10 | 未发现 `status: candidate` 或 `status: confirmed` 被 AI 擅自写入；三份均 `draft`，符合 §15.4 状态纪律 |

## 5. 逐份结论

| 文档 | 结论 | 理由 |
|---|---|---|
| `.artifacts/ui-design/ui-design-v0.2.md` | **驳回（保持 draft）**，修 B1–B5 后可再评 candidate | 决策记录与系统设计 v0.2 对齐良好；但正文/映射/AC 残留 D39 之前的 tier/墓碑/预检条款，且 D44 与迁移预览、D40/D42 与映射行、D29 与 AC-06 存在可直接指出的矛盾（B1–B5）。属文本清理，改动量小 |
| `.artifacts/impl-spec/backup-protocol-v0.1.md` | **驳回（保持 draft）**，修 B6–B8 + S1–S4 后可再评 candidate | 威胁模型、容器骨架、错误码雏形完整；但 §0 与 §4 自相矛盾、关闭 L2 多出认证、密钥层次把本机 DEK 绑在登录后（B6–B8），以及 AAD 域分离/挑战绑定/版本并发/随机 nonce 边界四项协议级安全缺口（S1–S4）需在进实施规范前定稿 |
| `.artifacts/impl-spec/migration-format-v0.1.md` | **驳回（保持 draft，转向 candidate 前需先解 B4/B5）**，并补 S10–S12 | Google 迁移码字段、分批、真机验证清单与安全页要求齐全；阻断来自与 UI 侧 D24/D44 的冲突（B4/B5，主要改 UI 侧）；自身需补解析分层边界与批次生命周期（S10/S11）及单条 otpauth 规则（S12） |

**推荐状态**：三份均**保持 `draft`**；不推荐升 `candidate`（blocking 未清）；`confirmed` 留给宿主人类。修完 blocking 后由独立 Judge 复审（review-003），再考虑 `candidate`。本轮未触发 retry cap（对三份文档的首轮独立审查）。

## 6. 复审检查清单（review-003 用）

1. B1–B8 逐条引用改后行号核对；尤其确认 UI §5.2/§5.10/AC-06/AC-26、backup §0/§1/§4.4 已单一事实源化。
2. 新 AAD 规范串在 body / wrapped_dek / recovery_wrapped / verifier 四处的**字面差异**；KDF 参数是否已入 AAD；verifier 密钥与验证明文写明。
3. challenge 的存储键、签名覆盖串、TTL、一次性、会话绑定是否写明；并发覆盖是否改为版本前置条件且用例 11 同步更新。
4. 本地 DEK 与 L1 备份密钥拆分后，离线首次添加、首次登录、恢复落本地、退出登录、清空本机五条路径是否闭环。
5. 迁移解析的单条/容器级拒绝与条目级跳过的分界表；batch 内存上限、TTL、清理时机；单条 otpauth 边界；与 UI D24/D44 口径一致。
6. 窗口隐私/防窥页面矩阵、D29 例外、恢复码复制按钮处置、UI-AC 新增项是否落盘。
7. 三份文档 status 仍为 `draft`，索引路径修正（I3），且无 AI 写入的 `confirmed`。
