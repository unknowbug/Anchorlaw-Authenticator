# 审查意见 review-004 — 第三轮定点复核（B9/B10 与 R1–R10）

- 审查角色：隔离 Judge（anchor.judge），只出意见，不改任何产物 status
- 日期：2026-12-19
- git HEAD：`cf08491` "fix: address review-003 B9/B10 and should-fix R1-R10; add acceptance criteria artifact"；工作区干净
- 复核对象：`.artifacts/impl-spec/migration-format-v0.2.md`、`.artifacts/ui-design/ui-design-v0.3.md`、`.artifacts/impl-spec/backup-protocol-v0.2.md`、`harmony-2fa-authenticator-design-v0.2.md`、新增 `.artifacts/impl-spec/acceptance-criteria-v0.1.md`、`design/build_ui.py` + v0.25 画板、`.artifacts/index.yaml`
- 基线：review-003（B9、B10、R1–R10）

## 0. 三源核对

| 源 | 结果 |
|---|---|
| `.artifacts` | 四份文档 status 均为 `draft`（ui-design-v0.3.md:4、backup-protocol-v0.2.md:4、migration-format-v0.2.md:4、acceptance-criteria-v0.1.md:4）；全量无 `status: candidate` / `status: confirmed` |
| git diff `a3f1d16..cf08491` | 变更文件与 lead 描述一致：migration v0.2（repeated 规则、字符/字节）、ui v0.3（§5.5 清空范围、§5.10 矩阵）、backup v0.2（单位、AAD 命名、request_hash）、系统设计 v0.2（指针/导入/修改口令）、acceptance-criteria 新增、index、design v0.25（36 画板文案） |
| 索引 | `.artifacts/index.yaml` 新增 `impl-spec:acceptance-criteria-v0.1`（:215–220）与 `ui-design:judge-review-003`（:221）；路径实测 **0 条失效** |
| 画板 | `screens.json` 42 个唯一画板；`design/figcraft/Anchorlaw-Authenticator-v0.25.figcraft`；`design/README.md:1,9` v0.25；36_L2ChangePassphrase 文案已改为「新口令与新恢复码只对之后上传的备份生效；旧云端备份仍由旧口令保护」 |
| 副作用 | 本轮只写本文件；未改任何产物、未改 status、未改索引 |

## 1. 结论摘要

- **B9、B10 均已解决**；review-003 没有剩余 blocking。
- **R1、R2、R4、R6、R7、R8、R9、R10 已解决**；**R3 部分解决**；**R5 未解决**（与 lead 消息中「§4 token 内联」的描述不符，实际文件 §4 仍写「同 v0.2」）。
- 新发现 2 项轻微 should-fix（acceptance-criteria AC-30 项数与迁移规范不一致；UI 规范元数据仍写 v0.24 画板）与 2 项 info。
- **剩余 blocking：无。**
- **推荐状态：建议 `candidate`**（ui-design-v0.3、backup-protocol-v0.2、migration-format-v0.2、acceptance-criteria-v0.1 四份）；剩余 should-fix 不阻塞。`confirmed` 仅由宿主人类授予，本意见不含状态修改动作。

## 2. review-003 blocking 复核

| # | 状态 | 证据 |
|---|---|---|
| B9 迁移「重复字段取首个」与 repeated 冲突 | **已解决** | migration-format-v0.2.md:65「singular 字段重复出现时取首个；`otp_parameters`（field 1）是 repeated，**按出现顺序全部合并**（不丢弃）」；与 :48（每码 ≤10 条）、:60（单码 ≤2000 条）、:63（valid+skipped 汇总）一致 |
| B10 安全矩阵 14/41 归类错误 | **已解决** | ui-design-v0.3.md:227「14_AutoRestore_Toast 开（继承 02）…以 Vault 列表为底，含 issuer/account」；:222「41_DeleteItemConfirm 开/开 …确认框显示 issuer · account」；:223 的「关」清单已移出 14；:220 继承清单已移出 41；与 `build_ui.py` 基座（14→Vault，41→ItemMore）一致，矩阵判据与 D31 恢复自洽 |

## 3. review-003 should-fix R1–R10 复核

| # | 状态 | 证据 / 说明 |
|---|---|---|
| R1 系统设计文档指针指向旧版 | **已解决** | harmony-2fa-authenticator-design-v0.2.md:6 改为 ui-design-v0.3.md / backup-protocol-v0.2.md / migration-format-v0.2.md；:167「UI-AC（见 ui-design-v0.3.md §7 与 acceptance-criteria）」；全文 grep 无旧版指针残留（仅 supersedes 字段出现旧名） |
| R2 系统设计导入流程未分单条/批量 | **已解决** | harmony…v0.2.md:112「单条 otpauth:// 扫码直接添加（D44）；批量 otpauth-migration:// → 解析…→ 17 预览 → 确认写入」 |
| R3 修改口令后旧云端备份仍可用旧口令/旧恢复码 | **部分解决** | 画板 36 文案已改（`screens.json`：「新口令与新恢复码只对之后上传的备份生效；旧云端备份仍由旧口令保护」，知晓勾选同口径）；系统设计 v0.2:104 已加「新口令/新恢复码只对之后上传的备份生效；旧云端备份仍由旧口令保护」；**但** backup-protocol-v0.2.md:120 的「修改」流程仍只有「生成新恢复码（旧作废）→ 展示」，未提供立即上传覆盖提示，也未限定「旧作废」仅指本地/后续上传；ui-design-v0.3.md:184 仍写「展示新恢复码（旧作废）」。→ 剩余 should-fix（不阻塞）：两处补「旧云端备份在下次覆盖前仍由旧口令/旧恢复码保护，并提供立即上传覆盖」 |
| R4 字符/字节单位不一致 | **已解决** | backup-protocol-v0.2.md:58、migration-format-v0.2.md:62、:77 三处统一为「issuer ≤64 字符（UTF-8 ≤256 字节）；account/name/label ≤128 字符（UTF-8 ≤512 字节）」 |
| R5 §4 token 未内联 | **未解决** | ui-design-v0.3.md:143 仍是「颜色、字体、尺寸、动效同 v0.2（浅色 / 深色 token 不变）」；本次 diff 未触及 §4。lead 消息中「§4 token 内联」与实际文件不符。→ 剩余 should-fix（不阻塞）：内联完整 token 表或指向 `design/README.md` 的 token 表（README:94–110），并消除对已取代 v0.2 的依赖 |
| R6 AAD 命名/编码 | **已解决** | backup-protocol-v0.2.md:87 改为 `…|<base64(body.salt)>`，并注明「RFC 4648 标准编码，含 padding」；与 :69 容器字段 `body.salt` 一致；wrapped_dek / recovery_wrapped 的 `kdf.salt_b64` 保持同一编码约定 |
| R7 request_hash 取值 | **已解决** | backup-protocol-v0.2.md:141「`request_hash` = SHA-256(请求体原始字节)；GET/DELETE 无请求体 → SHA-256(空串)」 |
| R8 清空本机范围 | **已解决** | ui-design-v0.3.md:179 列明：本机全部条目、`local_dek` 及 HUKS 包裹、`l2_state`、`gate_last_ok_at`/`last_account_openid`/`last_backup_at` 与内存缓存；不清云端备份、不删留痕。残余 info：未列 `vault_id`/`device_id`（清空后重新初始化时可再生，建议补一句） |
| R9 独立 acceptance-criteria artifact | **已解决** | 新增 `.artifacts/impl-spec/acceptance-criteria-v0.1.md`（kind: criteria，status draft，64 行；A 安全门控 / B 本地加密与 TOTP / C L2 与云备份 / D 迁移与安全展示 + 边界声明，每条带来源）；index 已登记且路径有效 |
| R10 矩阵缺 08_Settings | **已解决** | ui-design-v0.3.md:217 新增「08_Settings 关 关 设置列表无码/密钥」行 |

## 4. 剩余 blocking

**无。**

## 5. 剩余 should-fix（不阻塞，建议记 debt 或顺手修）

| # | 位置 | 问题 | 建议 |
|---|---|---|---|
| S-a（R5 遗留） | ui-design-v0.3.md:143 | §4 仍写「同 v0.2」，v0.2 已被取代且含旧口径 | 内联颜色/字号/尺寸 token 表，或指向 `design/README.md:94–110` 的 token 表并删除对 v0.2 的依赖 |
| S-b（R3 遗留） | backup-protocol-v0.2.md:120；ui-design-v0.3.md:184 | 「修改口令」流程未提供立即上传覆盖引导；「旧作废」未限定本地/后续上传（旧云端 L2 容器在覆盖前仍可被旧口令与旧恢复码解开） | 两处补与画板 36 / 系统设计 v0.2:104 相同的限定语，并在修改完成页提供「立即上传覆盖（13 + 系统认证）」 |
| S-c（新） | acceptance-criteria-v0.1.md:59（AC-30） | 写「Google 双向真机验证清单（12 项）」，但 migration-format-v0.2.md §4 实际为 **11 项**（1–11） | 改为 11 项，或在迁移规范 §4 真正补足第 12 项 |
| S-d（新） | ui-design-v0.3.md:8、:81、:308 | 元数据仍写「v0.24 figcraft / 对齐 v0.24 画板」，实际设计源为 `Anchorlaw-Authenticator-v0.25.figcraft`（design/README.md:1,9），仅 36_L2ChangePassphrase 文案更新 | 更新 frontmatter mockups、§3 标题与变更记录为 v0.25 |

## 6. Info

| # | 观察 |
|---|---|
| I1 | ui-design-v0.3.md:179 清空范围未列 `vault_id`/`device_id`（R8 残余）；建议补一句「清空后下次初始化重新生成」 |
| I2 | acceptance-criteria-v0.1.md:44（AC-19）沿用「他次覆盖」笔误，应为「下次覆盖」；纯文字 |
| I3 | acceptance-criteria-v0.1.md AC-25「除 10_RecoveryCode 外，标记为开的页面…」与 ui v0.3 §5.10 矩阵（含 14/41 已改为开）一致；AC-20 已纳入修改口令提示口径 |
| I4 | 索引路径 0 失效；`ui-design:judge-review-003` 与 `impl-spec:acceptance-criteria-v0.1` 均已登记；三份旧版（v0.1/v0.2）保留在工作区且 `supersedes` 关系明确 |
| I5 | 本轮为文档审查，未执行实现测试；acceptance-criteria 的验证载体（仪器测试、组件/交互测试、真机手工清单）在 stage 2/3 落地时需按判据逐条验证 |

## 7. 推荐状态

| 文档 | 推荐 |
|---|---|
| `.artifacts/ui-design/ui-design-v0.3.md` | 建议 `candidate`（S-a、S-b、S-d 为 should-fix，不阻塞） |
| `.artifacts/impl-spec/backup-protocol-v0.2.md` | 建议 `candidate`（S-b 为 should-fix，不阻塞） |
| `.artifacts/impl-spec/migration-format-v0.2.md` | 建议 `candidate`（无剩余项） |
| `.artifacts/impl-spec/acceptance-criteria-v0.1.md` | 建议 `candidate`（S-c、I2 为 should-fix/info，不阻塞） |

`confirmed` 仅由宿主人类授予；本意见只写了 `.investigations/ui-design-alignment/review-004.md`，未修改任何产物 status。
