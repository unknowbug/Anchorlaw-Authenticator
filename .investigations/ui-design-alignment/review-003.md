# 审查意见 review-003 — 第二轮复审（UI 规范 v0.3 / 备份协议 v0.2 / 迁移格式 v0.2）

- 审查角色：隔离 Judge（anchor.judge），只出意见，不改任何产物 status
- 日期：2026-12-19
- 审查对象（`.artifacts` 快照，git HEAD `a3f1d16`）：
  1. `.artifacts/ui-design/ui-design-v0.3.md`（取代 v0.2）
  2. `.artifacts/impl-spec/backup-protocol-v0.2.md`（取代 v0.1）
  3. `.artifacts/impl-spec/migration-format-v0.2.md`（取代 v0.1）
- 对照：`harmony-2fa-authenticator-design-v0.2.md`（已改 local_dek / backup_dek_L1）、`.artifacts/index.yaml`、`design/README.md`、`design/build_ui.py`、`design/scripts/screens.json`、review-002、security-review-001、gap-check-001

## 0. 三源核对

| 源 | 结果 |
|---|---|
| `.artifacts` 快照 | 三份新文档 status 均为 `draft`（ui-design-v0.3.md:4、backup-protocol-v0.2.md:4、migration-format-v0.2.md:4）；`.artifacts` 下全量 grep 无 `status: candidate` / `status: confirmed` |
| git | HEAD `a3f1d16` "fix: address review-002 - specs v0.2/v0.3, index paths, recovery page copy button removed"；工作区干净；提交含 3 份新规范、系统设计 v0.2 修订、index、design v0.24、security-review-001 标注 |
| 索引 | `.artifacts/index.yaml` 已加 `ui-design:ui-design-v0.3`、`impl-spec:backup-protocol-v0.2`、`impl-spec:migration-format-v0.2`、`ui-design:judge-review-002`；路径实测 **0 条失效**（`../../design/...` 等已改为 `../...`） |
| 画板/设计源 | `screens.json` 42 个唯一画板；`design/figcraft/Anchorlaw-Authenticator-v0.24.figcraft`；`design/README.md:1` v0.24；`screens.json` 中已无「复制恢复码」；`build_ui.py` 删除对应文本；10_RecoveryCode 文案含「本页允许截屏保存」 |
| 历史记录 | `security-review-001.md` 已按 D24/D27 标注取代（T7、§5.6、§6 清单）；`gap-check-001.md` 为历史记录未改 |
| 副作用 | 本轮只写本文件；未改任何产物、未改 status、未改索引、未跑实现测试（文档审查，无代码可测） |

## 1. 结论摘要

- **review-002 的 B1–B8 全部已解决**（证据见 §2）。
- **S1–S19 均已处置**（证据见 §3）；**S20（独立 acceptance-criteria artifact）仍未处理**，保持 should-fix。
- **新引入 2 处直接矛盾（新 blocking）**：
  - **B9**：迁移格式 v0.2 §1.2 的「重复字段取首个」与同一文档的 repeated `otp_parameters`（每码 ≤10 条 / 单码最多 2000 条）直接冲突，按字面实现只会导入第一条。
  - **B10**：UI 规范 v0.3 §5.10 页面安全矩阵把 `14_AutoRestore_Toast` 与 `41_DeleteItemConfirm` 归为「关/关」或继承到「关」的页面，但这两个画板实际渲染了 issuer/account（或整个 Vault 列表），与矩阵自身「列表含 issuer/account/码 → 开/开」的判据和 D31「全部敏感页生效」矛盾。
- **推荐状态**：三份**保持 `draft`**；B9、B10 均为单行文本修正，修完即可建议升 `candidate`（定点复核即可，无需重跑全量）；`confirmed` 仅由宿主人类授予。

## 2. review-002 blocking B1–B8 逐项复核

| # | 状态 | 证据（新规范行号） |
|---|---|---|
| B1 旧 tier/墓碑残留 | **已解决** | ui-design-v0.3.md:155「无 tier、无 status/墓碑；所有条目过 Gate 后本地直接可见（与 L2 无关，D39）」；UI-AC-12:267「无 tier 字段」；backup-protocol-v0.2.md:58「无 tier/status/rev」；全文无「tier=2 锁定占位」 |
| B2 42 清空本机映射误写系统认证 | **已解决** | ui-design-v0.3.md:120「42_ClearLocalConfirm 清空本机数据确认（仅二次确认，无系统认证）」；§5.7:197 仅云端三类需认证；UI-AC-34:289；画板 42 无认证文案 |
| B3 恢复码页窗口隐私模式例外 | **已解决** | ui-design-v0.3.md:222 矩阵「10_RecoveryCode（唯一例外）关（允许截屏）/ 开」；UI-AC-06:261「除 10_RecoveryCode…」；UI-AC-17:272「允许截屏、无窗口隐私模式、独立整页、无复制按钮」；§5.10 规则 232–235 |
| B4 生成前兼容性预检/画板 31 | **已解决** | ui-design-v0.3.md:201「不做兼容性预检、不弹不兼容窗（D24）」；UI-AC-26:281「不预检、不阻断、不剔除条目；不做 31 弹窗」；migration-format-v0.2.md:18 同口径；画板 31 不存在 |
| B5 D44 与批量预览冲突 | **已解决** | ui-design-v0.3.md:65 D44「单条 otpauth:// 扫码直接添加；批量 otpauth-migration:// 仍走 17_Transfer_Import 预览确认」；§5.4:173；§5.8:204；UI-AC-19:274 / AC-33:288；migration-format-v0.2.md:17–19、66 |
| B6 备份协议 §0 泛化认证 | **已解决** | backup-protocol-v0.2.md:19「覆盖上传（仅已有备份）、手动覆盖本机、删除云端；首次上传无需认证；空库自动下载无确认」；§4.2:107；§4.3:113–114；与 D10/D40 一致 |
| B7 关闭 L2 多出系统认证 | **已解决** | backup-protocol-v0.2.md:20「关闭/启用 L2：确认框 + 口令验证（不含系统认证）」；§4.4:121「29 确认（无系统认证）」；ui-design-v0.3.md:183、§3 画板 29:112、UI-AC-27:282 一致 |
| B8 密钥层次（本机 DEK 依赖登录） | **已解决** | backup-protocol-v0.2.md:28–30：`local_dek` 本机首次初始化随机 32B、离线可用、退出登录保留、清空本机才删；`backup_dek_L1` 服务端 KMS 按 openid、只用于 L1 云备份；§4.1:97–101（离线初始化/首次登录/退出）；§4.3:115 用 local_dek 重新加密写入本地（临时库→原子替换）；用例 1/2/14（156/157/169）；system design v0.2:30–31、84–85 同步；旧名 `vault_dek` 已无残留 |

## 3. review-002 should-fix S1–S20 处置

| # | 状态 | 证据 / 说明 |
|---|---|---|
| S1 AAD 域分离 + KDF 参数入 AAD + verifier | **已解决** | backup-protocol-v0.2.md:83–92 四种 AAD 字面各异；wrapped_dek/recovery_wrapped 的 kdf id/salt/iter 均入 AAD；verifier 明示「用 KEK 加密明文 H2FA-VERIFY，验证时解密比对」；body AAD 含 hkdf salt；openid 不入 AAD 并给出理由（L2 可离线启用） |
| S2 nonce / 子密钥 | **已解决** | backup-protocol-v0.2.md:81 HKDF-SHA256 每次上传随机 16B salt 派生 subkey、每容器新 salt+nonce、重试复用同密文、单密钥 ≤2^32 |
| S3 密钥证明防重放 | **已解决** | backup-protocol-v0.2.md:141 challenge 32B、120s、存储键 `(session_id, openid, operation, request_hash)`、一次性、端点需认证；§6:147–150 签名对象 `challenge\|method\|path\|sha256(body)`、用后删除、统一 403 |
| S4 覆盖并发版本前置 | **已解决** | backup-protocol-v0.2.md:105 meta 含 version；:109 首次 `If-None-Match:*`、覆盖 `If-Match:<version>`、409 `VERSION_MISMATCH`、刷新 meta 重新确认；用例 5:160、10:165 |
| S5 口令/恢复码派生与退避 | **已解决** | backup-protocol-v0.2.md:36–39 归一化 UTF-8/NFKC、10–128、Top-1000 黑名单、每次换新 16B salt、恢复码大小写/分隔符处理、退避 5 次起 30s 翻倍上限 5min、落盘重置条件 |
| S6 关闭 L2 遗留 | **已解决** | backup-protocol-v0.2.md:121 丢弃 l2_state 与恢复码 + 提示旧 L2 备份仍需口令 + 提供「立即上传为 L1（覆盖云端）」；ui-design-v0.3.md:183；用例 11:166 |
| S7 L2 包裹态本地存储 | **已解决** | backup-protocol-v0.2.md:31、119 写本地 `l2_state`（仅 wrapped + kdf 参数）；ui-design-v0.3.md:187；明文 L2_DEK 仅内存 |
| S8 启用 L2 时云端仍为 L1 | **已解决** | backup-protocol-v0.2.md:119 提示 + 立即上传引导；ui-design-v0.3.md:182；用例 12:167 |
| S9 恢复落本地重加密/原子性 | **已解决** | backup-protocol-v0.2.md:115 校验→local_dek 重加密→事务（临时库→原子替换）→失败不触碰→采用 payload vault_id |
| S10 迁移解析边界 | **已解决（但引入新 B9）** | migration-format-v0.2.md:54–65 分层表：输入 96 KiB / 解码后 64 KiB / 顶层 version+batch_size[1,1000]+batch_index+单码 2000 条 / 编码层 varint≤10B、字段号>0、wire type 0/1/2/5、长度前缀≤剩余 / 条目级 skip+计数；"越界拒绝 vs 超限跳过"已分层 |
| S11 批次生命周期 | **已解决** | migration-format-v0.2.md:68–72 仅内存、≤10 batch_id/合计 ≤2000 条、超限丢弃最旧并提示、锁屏/后台/退出/清空/重启清空、重复 `(batch_id,batch_index)` 规则固定、不进任何备份 |
| S12 单条 otpauth 边界与 UI 归属 | **已解决** | migration-format-v0.2.md:17（V1 只做导入；生成展示页 P1）、:76–78（host 仅 totp、label 解码、issuer 优先、拒绝重复 query、严格 Base32、digits 6/8、period 15–120、长度上限、RFC 缺省）；ui-design-v0.3.md:173、§8:293 |
| S13 窗口隐私/防窥矩阵 | **已解决（矩阵有两行错误，见 B10）** | ui-design-v0.3.md:211–235 页面矩阵 + 单一控制器/引用计数/await 成功才渲染/fail-closed/后台清栈/anti-peep 先取初始态再订阅/离开 off；AC-06:261 |
| S14 恢复码页复制按钮 | **已解决** | `screens.json` 无「复制恢复码」；build_ui.py 已删；design/README.md:28；ui-design-v0.3.md:94、222；UI-AC-17:272 |
| S15 退出登录语义 | **已解决** | ui-design-v0.3.md:48 D27「退出不清本地 DEK」；backup-protocol-v0.2.md:101；security-review-001.md §5.6 已标「已被 D27 取代」 |
| S16 错误码/版本兼容 | **已解决** | backup-protocol-v0.2.md:143 400/401(session_expired)/403/404/409×2/413/422×2/429(retry_after)/503、`{code,message,retryable}`、会话过期重登、未知格式拒绝不改本地、最低版本提示升级 |
| S17 API/会话细节 | **已解决** | backup-protocol-v0.2.md:134–141 exchange(PKCE/state/一次性)、refresh、logout、meta 需认证、Idempotency-Key、challenge 需认证；`vault_dek_wrapped_to_device` 字段已删 |
| S18 覆盖写语义 | **已解决** | `X-Overwrite` 已删，改为 `If-None-Match:*` / `If-Match:<version>`（109、139） |
| S19 UI-AC 覆盖缺口 | **已解决** | ui-design-v0.3.md:285–289 新增 UI-AC-30(D43)、31(D44)、32(D39 本地)、33(单条/批量)、34(42 仅确认)；D29 由 AC-17 覆盖；D24 由 AC-26 覆盖 |
| S20 独立 acceptance-criteria artifact | **未处理** | `.artifacts/` 仍只有 ui-design/、impl-spec/、index.yaml；三份规范内嵌 AC 未独立落盘 |

## 4. 剩余 blocking（新引入，2 项）

| # | 位置 | 问题 | 处置建议 |
|---|---|---|---|
| B9 | migration-format-v0.2.md:65 | 「重复字段取首个」与同一文档的 repeated `otp_parameters`（:28 定义 repeated；:60「单码 otp_parameters 数 ≤ 2000」；:48「每码最多 10 条」；:63「valid 条目 + skipped」）直接矛盾。按字面实现时，含多条目的迁移码只会保留第一条，Google 导出码的批量导入失效 | 改为：「singular 字段（version/batch_size/batch_index/batch_id 及 OtpParameters 内各字段）重复出现时取首个；`otp_parameters`（field 1）为 repeated，按出现顺序合并，总量受 :60 上限约束；未知字段忽略」 |
| B10 | ui-design-v0.3.md:219,223（§5.10 矩阵） | 矩阵判据（:216「列表含 issuer/account/码 → 开/开」）与 D31「全部敏感页生效」要求覆盖含 issuer/account 的页面；但：(a) `14_AutoRestore_Toast` 被列入 :223「关/关」，画板 14 实际以 Vault 列表为底（`build_ui.py` `screen_auto_restore` 基座为 `screen_vault`，`screens.json` 含 `GitHub / me@x.com / alice@ / root@`）；(b) `41_DeleteItemConfirm` 在 :219「继承所在页」，其所在页 44 列 :223 为「关/关」，而画板 41 弹窗明文显示「从本机删除『GitHub · me@x.com』」（`screens.json` 含 issuer/account） | 把 14、41 显式改为「开 / 开」（或 41 继承 04_Detail），14 继承 02_Vault；复核其余继承行（05→02、13/20/24/25/26/46→12/19/16 等）与各自 `build_ui.py` 基座一致；建议在矩阵旁注明「继承所在页」按 `build_ui.py` 基座判定 |

## 5. 剩余 should-fix（不阻塞）

| # | 位置 | 问题 | 处置建议 |
|---|---|---|---|
| R1 | harmony-2fa-authenticator-design-v0.2.md:6,167 | 文档头部仍指向已取代的 `ui-design-v0.2.md` / `backup-protocol-v0.1.md` / `migration-format-v0.1.md`；第 167 行仍写「UI-AC（见 ui-design-v0.2.md §7）」——v0.2 仍含 B1–B5 旧口径，读者容易被引到失效版本 | 改为 `ui-design-v0.3.md`、`backup-protocol-v0.2.md`、`migration-format-v0.2.md`；全文复核旧版本文件名引用 |
| R2 | harmony-2fa-authenticator-design-v0.2.md:112 | 「导入：… → 17 预览 → 确认写入」未区分单条/批量，与 D44（单条直接添加）及 ui-design-v0.3.md:65、173 的限定不一致 | 改为「批量 → 17 预览确认；单条 otpauth:// 直接添加（D44）」 |
| R3 | backup-protocol-v0.2.md:120；ui-design-v0.3.md:183；画板 36 文案 | 「修改口令」只换本地 wrapped 态并生成新恢复码，未像启用/关闭那样提供「立即上传覆盖」；在下次上传前，云端旧 L2 容器仍可被**旧口令/旧恢复码**解开。画板 36 文案「修改后旧口令与旧恢复码立即失效」对云端旧备份不成立 | 修改流程补「提示并引导立即上传（覆盖，走 13 + 系统认证）」；画板 36/§5.6 文案改为「本机旧口令与旧恢复码立即失效；云端现有 L2 备份在下次覆盖前仍由旧口令/旧恢复码保护」 |
| R4 | backup-protocol-v0.2.md:58；migration-format-v0.2.md:62,77 | 同一校验规则单位不一致：backup「issuer ≤64 字符、account ≤128 字符」；migration §1.2「issuer ≤64 字节 UTF-8、name ≤128 字节 UTF-8」；migration §2「issuer ≤64 字符、label ≤128 字符」 | 统一为字节（UTF-8）或 Unicode 码点，并让「共用条目校验函数」引用同一常量表 |
| R5 | ui-design-v0.3.md:143 | §4 令牌值全部委托给已取代的 v0.2（「同 v0.2」）；AC-16 仍写「符合 §4」 | 将颜色/字号/尺寸 token 表内联进 v0.3，或明确指向 `design/README.md` 的 token 表（README:94–110 仍在） |
| R6 | backup-protocol-v0.2.md:87 vs :69 | body AAD 模板写 `<body.hkdf_salt_b64>`，容器字段名为 `body.salt`；salt 的 base64 变体（标准/无换行/带 padding）未写明 | 字段名统一（`body.salt_b64` 或改声明），并写明「标准 base64、带 `=` padding、无换行」；同样注明 `kdf.salt_b64`、`recovery_kdf.salt_b64` 的编码规则 |
| R7 | backup-protocol-v0.2.md:141,147 | `request_hash` 仅在上传路径定义为 `sha256(container)`；下载/删除路径的 `request_hash` 取值与签名对象中的 `sha256(body)` 对空 body 的规则未写 | 写明：下载/删除 `request_hash = sha256(empty)` 或 `= ""` 的统一规则；签名串分隔符与字节编码（UTF-8）固定 |
| R8 | backup-protocol-v0.2.md:29,39；ui-design-v0.3.md:178,187 | 「清空本机」范围未列全：仅写删 local_dek；`l2_state`、恢复码、`vault_id`、`last_account_openid`、退避计数是否一并清除未写（§1:39 只提退避计数复位） | 明确清空本机 = 删除条目 + local_dek + l2_state + recovery + vault_id + last_account_openid（或逐项列明保留项）；与画板 42「删除本机全部验证码条目与本地密钥」对齐 |
| R9 | `.artifacts/`（S20 遗留） | 仍无独立 acceptance-criteria artifact | stage 1 输入契约单独落盘判据文件并在 index 登记 |
| R10 | ui-design-v0.3.md §5.10 矩阵 | 矩阵未列 `08_Settings`（及 26/47 之外的一些 overlay 基座说明），完整性欠佳 | 补 08_Settings 行（关/关 或按实际）；确认 26/47 等继承行标注 |

## 6. Info

| # | 观察 |
|---|---|
| I1 | ui-design-v0.3.md:137 导航仍写「Transfer(15/16/17/31已删/48)」，保留已删画板号文字，仅可读性问题 |
| I2 | 详情码字号从 v0.2 的 52 改为 v0.3 §4 的 54，与画板一致，无异议 |
| I3 | backup-protocol-v0.2.md:92 说明 openid 不入 AAD（L2 可离线启用），可接受；账号隔离依赖服务端按会话 openid 存取实体，隐私政策已披露 L1 服务端可解密 |
| I4 | backup-protocol-v0.2.md:30 `backup_dek_L1` 由服务端按 openid 托管、客户端仅内存取用；新设备恢复 L1 依赖服务端下发该密钥——与「L1 服务端可解密」口径一致 |
| I5 | security-review-001.md 的 T7 / §5.6 / §6 已按 D24、D27 标注取代，旧文保留可接受；gap-check-001.md 中 C19、E 段落为历史记录，引用时需注明已被 D39 取代 |
| I6 | 三份新文档与 index 中均无 AI 写入的 `candidate`/`confirmed`；索引路径实测 0 失效 |
| I7 | `design/README.md` 已更新到 v0.24（42 画板、10 恢复码无复制按钮）；`build_ui.py` 中仍属设计生成器，scanner 的 missing-anchor 警告不属本轮规范范围 |
| I8 | 本轮为文档审查，未执行任何实现测试；备份/迁移的 API 与 KDF/证明路径需在实现阶段按验收用例 1–15、真机清单 1–11 实测 |

## 7. 推荐状态与复审路径

| 文档 | 推荐状态 | 理由 |
|---|---|---|
| `ui-design-v0.3.md` | **保持 draft**；B10 一行矩阵修正后建议 `candidate` | B1–B5、S13/S14/S19 已闭环；仅 §5.10 矩阵两行（14、41）与自身判据/D31 矛盾 |
| `backup-protocol-v0.2.md` | **保持 draft**；无需为 blocking 改动，R1–R8 记录为 debt 即可建议 `candidate` | B6–B8、S1–S9、S15–S18 全部落实且经行号核对；剩余项为边界精度与提示引导 |
| `migration-format-v0.2.md` | **保持 draft**；B9 一句修正后建议 `candidate` | S10–S12 已闭环；仅 :65「重复字段取首个」与 repeated 字段矛盾需改写 |

- 结论：**当前不推荐升 `candidate`**（B9、B10 未清）；两处均为单句修改，修复后由 Judge 做定点复核（review-004，仅核 B9/B10 与 R1/R3 是否顺带处理）即可给出 `candidate` 建议。
- `confirmed` 仅由宿主人类授予；本意见不含任何状态修改动作，只写了本文件。
