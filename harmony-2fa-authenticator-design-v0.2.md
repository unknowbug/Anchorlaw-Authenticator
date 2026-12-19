# 鸿蒙 2FA 验证器设计文档 v0.2

> 版本 v0.2 · 2026-12-19 · 取代 v0.1（`harmony-2fa-authenticator-design.md`）
> 目标平台：HarmonyOS 6.0.0 (API 20)+，ArkTS / ArkUI Stage 模型
> 产品名：英文 Anchorlaw-Authenticator，中文 AA验证器
> 所有决策编号（D1–D45）与 UI 规范见 `.artifacts/ui-design/ui-design-v0.3.md`；备份协议见 `.artifacts/impl-spec/backup-protocol-v0.2.md`；迁移格式见 `.artifacts/impl-spec/migration-format-v0.2.md`。

## 1. 目标与非目标

### 目标
1. **TOTP 验证器**：扫码 / 手动添加、6/8 位、SHA1/SHA256/SHA512、周期 15–120 秒（默认 30）、倒计时、复制。
2. **启动门控**：每次进入 App 通过系统认证（人脸/指纹/PIN）；PIN 永远保底；人脸只接受 ATL4。认证界面由系统 UserAuthenticationKit 弹出，App 不自绘。
3. **云备份（华为账号）**：
   - **L1**（默认）：华为账号 + 服务端托管 L1 备份密钥（backup_dek_L1），无需口令；
   - **L2**（可选）：对整个云端备份再加一层「隐私口令」加密（整库 L2 或全库 L1，二选一，不做部分）；
   - 只保留**一份**云端备份实体；从不自动上传；上传前检查已有备份 → 确认覆盖；仅当本机 0 条且已登录时自动下载恢复。
4. **迁移**：只走二维码（Google 兼容 `otpauth-migration://` 批量码 + 单条 `otpauth://`），无本地文件导出。

### 非目标
- FIDO2 / Passkey；通知式批准；密码管理器/自动填充。
- 条目编辑（只能删除）；重复条目检测（允许重复，用户自行删除）。
- 合并本机与云端（V1 不做）。
- 「高敏」条目级二次加密/机主注视门控（因系统无公开能力，已取消）。
- 防系统设置清除数据（普通应用无此能力，靠云备份恢复兜底）。

## 2. 术语与命名

| 术语 | 含义 |
|---|---|
| local_dek | 本机数据加密密钥（32B）：本机初始化时生成（不依赖登录），由 HUKS `vault_key` 包裹；只加密本机条目 |
| backup_dek_L1 | L1 云备份密钥（32B）：服务端 KMS 按 openid 托管/生成；只加密 L1 云备份 body（经 HKDF 派生每次上传子密钥） |
| L2_DEK | L2 备份用的独立 32B 密钥，由口令派生 KEK 包裹 |
| KEK | 口令派生密钥（PBKDF2-HMAC-SHA256，salt 16B，iter ≥ 600000） |
| 恢复码 | 16 字节随机（32 hex，一次性展示），用于找回 L2 |
| ATL | AuthTrustLevel：ATL1=10000 … ATL4=40000 |
| authToken | UserAuthenticationKit 返回的短时认证凭据（喂给 HUKS） |
| Gate | 门控页（应用自己的等待验证页，不是系统认证界面） |

## 3. 总体架构

```
ArkUI 层：GatePage / VaultPage（Tab 0）/ SettingsPage（Tab 1）/
          DetailPage（右上「⋯」→ 条目设置）/ AddPage / ManualAdd /
          L2 相关页 / 备份相关页 / 转移账户页 / 关于 / 隐私政策 / 导出留痕
应用服务（纯逻辑）：
  AuthGate（UserAuthenticationKit）、TotpEngine（RFC 6238/4226）、
  VaultStore（RelationalStore 加密记录）、KeyManager（HUKS / local_dek / backup_dek_L1 / L2_DEK / KEK）、
  BackupService（单实体云备份、L1/L2）、AccountService（Account Kit + 后端会话）、
  MigrationCodec（otpauth-migration / otpauth）、TransferQrGuard（隐私模式/防窥/PIN 门禁）、
  ExportAuditLog（append-only，随系统云备份同步）、SystemPrivacy（窗口隐私/防窥/超级隐私/剪贴板）
系统与存储：HUKS、RelationalStore/Preferences、CloudFoundationKit、Account Kit、
          Scan Kit、BackupExtensionAbility（仅留痕）、Window privacy、dlpAntiPeep、superPrivacyMode
```

## 4. 数据模型

### 4.1 本地条目 `totp_items`（RelationalStore）
| 字段 | 类型 | 说明 |
|---|---|---|
| id | TEXT PK | UUID |
| issuer / account | TEXT | 发行方 / 账号（加密存储，列表解密显示） |
| secret_cipher | BLOB | 用 local_dek 的 AES-256-GCM 密文 |
| algorithm | TEXT | SHA1（默认）/ SHA256 / SHA512 |
| digits | INTEGER | 6 / 8 |
| period | INTEGER | 15–120，默认 30 |
| sort_order | INTEGER | 手动排序（40_SortMode） |
| created_at / updated_at | INTEGER | 毫秒 |

（移除 `tier`、`status`、`rev`：无高敏、无墓碑、无合并。）

### 4.2 本地密钥/状态（Preferences + HUKS）
`local_dek_wrapped`（HUKS `vault_key` 包裹 local_dek）、`gate_last_ok_at`、`device_id`、`last_account_openid`、`last_backup_at`、`l2_salt` / `l2_iter` / `l2_wrapped_dek` / `l2_verifier` / `recovery_wrapped`、`免重复认证` 设置、`显示一次性密码` 开关（**不持久化**，锁定复位）。

## 5. 启动门控（AuthGate）
- 进入页面检查认证能力并自动 start 一次；失败/取消不自动重试。
- authType 集合：FACE 仅当 enrolled 且 `getAvailableStatus(FACE, ATL4)==SUCCESS`；FINGERPRINT enrolled 即可；**PIN 恒加**。
- 认证成功 → authToken → HUKS 解 `local_dek_wrapped` → 解密条目 → 进入主界面。
- 退后台 / 超时 / 手动锁定 → 清栈 → 清内存密钥/解密条目 → LOCKED → GatePage；隐私覆盖层先盖。
- 免重复认证：默认关闭（0 秒），可选 15/30/60 秒。
- 设备不支持 ATL4 人脸：不显示人脸选项，**不显示任何设备能力兼容提示**。
- 认证弹窗是系统 UI（UserAuthenticationKit），WidgetParam 只能配 title/navigationButtonText。

## 6. 本地加密与密钥层次
- 本机条目：AES-256-GCM(local_dek)，每份数据独立 12B nonce，16B tag；AAD 含 item id / vault_id。
- `vault_key`（HUKS，AES-256-GCM + 用户认证访问控制）：包裹 local_dek；authToken 仅作 HUKS 放行凭据。
- L2（整库云备份）：见 §7 与备份协议。
- 口令规则：≥10 位 + 简单弱口令检测（全同字符、连续数字/字母、常见口令拒绝）。
- 剪贴板：复制 TOTP 码后 30 秒调用系统剪贴板 `clearDataSync()` 清空（先确认仍是本应用写入内容）。

## 7. 云备份（华为账号，L1 / L2 二态）

| | L1（L2 关闭） | L2（L2 开启） |
|---|---|---|
| 云端内容 | 全部条目，backup_dek_L1（HKDF 每次上转子密钥）加密，服务端 KMS 托管 | 全部条目，L2_DEK（HKDF 每次上转子密钥）加密；L2_DEK 由 KEK(口令) 包裹 |
| 上传 | 手动；需要会话 | 手动；需口令解锁（会话内缓存，锁屏/退后台失效） |
| 恢复 | 登录即可 | 需口令（或恢复码） |
| 服务端 | 原则上可解密（隐私政策明示） | 无法解密 |
| 本地看码 | 不受 L2 影响（只过 Gate） | 同左 |

流程要点：
- 从不上传自动；上传前 `GET meta` 检查已有备份 → 13 确认覆盖（+ 系统认证）。
- 仅本机 0 条 + 已登录 + 云端有备份 → 自动下载恢复；本机非空 → 24 数据对照（保持本机 / 用云端覆盖，覆盖需 25 确认 + 系统认证）。
- 账号绑定：记录 `last_account_openid`；换账号上传需二次确认，默认取消；退出登录不删除云端备份。
- L2 启用：20 确认 → 设口令 → 10 恢复码一次性展示（可截屏、独立整页）→ 完成（提示下次上传覆盖为 L2）。修改：36（新口令/新恢复码只对之后上传的备份生效；旧云端备份仍由旧口令保护）。关闭：29 确认 + 口令（无系统认证）→ 之后上传走 L1；现有 L2 备份在下次覆盖前仍需口令；恢复码作废。
- 服务端校验 HUKS 密钥证明（证书链 + 一次性 challenge + 应用 ID）。
- 详细信息（容器格式、AAD、API、错误码、验收）见 `backup-protocol-v0.2.md`。

## 8. 迁移（二维码）
- 批量码：Google 兼容 `otpauth-migration://offline?data=<urlencoded base64(protobuf)>`，每码 ≤10 条分批；TOTP、6/8 位、SHA1/256/512；period 无字段（Google 侧按 30s，页内提示核对）。
- 单条码：`otpauth://totp/...`（给微软等）。
- 生成前强制**系统 PIN**；显示前 `setWindowPrivacyMode(true)` 成功后才渲染；订阅 dlpAntiPeep（窥视 → 蒙层「二维码已隐藏，请确认安全后再查看。」）；**不做 30 秒自动关闭**；离开/切后台/锁屏即清除；不落盘、不进剪贴板、不写日志；每次生成记导出留痕。
- 导入：单条 `otpauth://` 扫码直接添加（D44）；批量 `otpauth-migration://` → 解析（限长、严格校验、跳过不支持的 HOTP/MD5/非 6/8 位并计数）→ 17 预览 → 确认写入；不查重；失败 → 48。
- 详见 `migration-format-v0.2.md`。

## 9. 安全特性
| 能力 | 用法 |
|---|---|
| 窗口隐私模式 | 敏感页 `setWindowPrivacyMode(true)`（需 `ohos.permission.PRIVACY_WINDOW`）；恢复码页例外允许截屏（独立整页、只含恢复码） |
| 防窥保护 dlpAntiPeep | 所有敏感页订阅；HIDE → 蒙层；需系统设置开启（全局 + 应用子开关），App 不能开启；文案见 26 |
| 超级隐私模式 | 设置页提示「建议开启防窥保护；开启超级隐私模式后相机不可用，无法扫描二维码添加 2FA 条目（可手动输入/从相册选择）」（27 画板为提示页） |
| 系统云备份 | 仅打包导出留痕（BackupExtensionAbility 只含留痕目录）；不含验证码与密钥 |
| 密钥证明 | 云备份上传/下发服务端校验 HUKS 证书链 + challenge + 应用 ID |
| 剪贴板 | 30 秒主动 `clearDataSync()`；不用 `ShareOption.INAPP` |

## 10. 权限与配置
- `ohos.permission.PRIVACY_WINDOW`（防截屏）
- `ohos.permission.INTERNET`、`ohos.permission.GET_NETWORK_INFO`（云备份）
- `BackupExtensionAbility`（module.json5，仅留痕目录）
- 相机权限：不申请（扫码由 Scan Kit 系统界面完成；相册识别用系统相册选择器）
- userAuth 不需单独权限

## 11. 错误处理与边界
- 认证失败/取消 → 停留 Gate，不显示数据，不自动重试。
- L2 口令错 → 统一「口令错误」；连续失败 → 指数退避「请稍后再试」。
- 备份损坏 / 解密失败 → 46 恢复失败，不改本机。
- 上传失败/离线 → 45 上传失败 + 重试。
- 导入畸形二维码 → 48 无法导入，不改数据。
- 重复条目 → 允许（不查重）。
- 删除条目/清空本机 → 仅二次确认；云端操作（覆盖上传/覆盖本机/删除云端备份）→ 确认 + 系统认证（PIN 或生物识别，人脸仅 ATL4）。
- 免重复认证默认 0 秒；显示一次性密码开关不持久化；L2 会话保持到锁屏/退后台。

## 12. 关键 API 清单（实现前先跑 API 小样）
- UserAuthenticationKit：`getAvailableStatus` / `getEnrolledState` / `getUserAuthInstance` / `start` / `on('result')`
- Universal Keystore Kit（HUKS）：`generateKeyItem` / `initSession` / `updateSession` / `finishSession` / 密钥证明（证书链）
- Crypto Architecture Kit：AES-256-GCM、PBKDF2、随机数
- ArkData：`relationalStore` / `preferences`（密钥材料优先 ASSET）
- Scan Kit：`scanBarcode` / 相册图片解码（按 SDK 能力）
- Account Kit：华为账号授权；CloudFoundationKit：云存储/云函数/云数据库
- Window：`setWindowPrivacyMode`
- DeviceSecurityKit：`dlpAntiPeep`、`superPrivacyMode`
- Pasteboard：`clearDataSync`
- CoreFileKit：`BackupExtensionAbility`（仅留痕）

## 13. 里程碑
- M1：工程骨架 + TOTP 引擎（SHA1/256/512、6/8 位、15–120s、RFC 向量）+ 本地存储/HUKS + 列表/详情/添加/手动排序
- M2：Gate（PIN 保底、人脸 ATL4）+ 隐私模式 + 防窥/超级隐私/剪贴板 + 删除/清空（仅确认）
- M3：云备份 L1（单实体、手动上传、覆盖确认、空库自动下载）+ 密钥证明 + 账号绑定
- M4：L2（口令/恢复码/整库加密）+ 迁移二维码（生成/导入）+ 导出留痕 + 系统云备份仅留痕
- M5：错误态、自动化测试（UI-AC/RFC 向量/真机迁移实测）、打包发布

## 14. 验收（摘要）
- RFC 4226/6238 向量（SHA1/256/512、6/8 位）全通过。
- 未认证不显示任何条目；人脸 ATL4 规则；宽限 0 秒退后台重认证。
- 云备份：不自动上传；覆盖必须确认；单实体；空库自动下载；L2 恢复需口令/恢复码。
- 迁移：Google 双向真机验证（见 migration-format §4）；截屏/防窥/离页清码。
- 破坏性操作确认规则：本机仅确认；云端确认 + 系统认证。
- UI-AC（见 ui-design-v0.3.md §7 与 acceptance-criteria）全部通过。

## 15. 待定 / 风险
- Google 迁移格式为社区逆向事实标准（参考实现最后推送 2024-01-16），需真机实测当前版本。
- HUKS 密钥证明、dlpAntiPeep、superPrivacyMode、相册解码等 API 需在目标设备/API 20 实测。
- 云函数/云存储/Account Kit 配额与资质；应用市场审核。
- 深色全页面、无障碍、单条 otpauth:// 二维码页、免重复弹窗、退出登录确认等 P1 画板。
