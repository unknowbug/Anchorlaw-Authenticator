---
id: backup-protocol-v0.1
kind: spec
status: draft
created: 2026-12-19
owner: lead
scope: 云备份协议 + 后端接口方案（草案，供讨论/确认后进实施规范）
---

# 云备份协议与后端规范 v0.1（草案）

## 0. 原则（来自已定决策）

- 云端每个华为账号只保留**一份**备份实体。
- **从不自动上传**：用户手动「上传备份」；上传前检查已有备份 → 警告并确认覆盖。
- 自动下载只在「本机 0 条 + 已登录 + 云端有备份」时发生。
- L2 = **整库**云端备份加密（全库 L2 或全库 L1，不做部分）；本地存储不受 L2 影响。
- 上传/下载/删除云端备份 = 二次确认 + 系统认证（PIN 或生物识别，人脸仅 ATL4）；上传还要求 HUKS 密钥证明服务端校验。
- 导出留痕只进系统云备份，不进业务云备份。
- V1 不做合并；删除条目直接删除；允许重复条目。

## 1. 密钥层次

| 名称 | 生成 | 存储 | 用途 |
|---|---|---|---|
| `vault_id` | 首次初始化随机 UUID | 本地 | 备份/容器标识 |
| `vault_dek` | 32 字节随机；首次 L1 登录时服务端生成 | 本地：HUKS `vault_key`（AES-256-GCM）包裹 → `vault_dek_wrapped`；服务端：KMS 按 `openid` 托管（L1） | 本机条目加密；L1 云备份加密 |
| `L2_DEK` | 启用 L2 时客户端随机 32 字节（与 vault_dek 独立） | 本地不长期明文存；每次由口令解包得到；内存会话保持到锁屏/退后台 | L2 云备份 body 加密 |
| `KEK` | `PBKDF2-HMAC-SHA256(passphrase, salt, iter, 32)` | 不落盘 | 包裹/解包 L2_DEK |
| `recovery_code` | 16 字节随机（显示为 32 hex，4×8 分组），一次性展示 | 用户抄写；不存储明文 | 丢失口令时解包 L2_DEK |
| `recovery_KEK` | `PBKDF2-HMAC-SHA256(recovery_code, salt2, iter, 32)` | 不落盘 | 包裹 `recovery_wrapped` |

KDF 参数：PBKDF2-HMAC-SHA256，`iter = 600000`（最低）；salt = 16 字节随机；输出 32 字节。若后续支持 Argon2id（m=64MiB,t=3,p=1），在容器中标记 `kdf_id`。

口令规则：最少 10 位；拒绝全同字符、连续数字/字母（如 `1234567890`、`aaaaaaaaaa`）、常见弱口令（内置短黑名单）；拒绝与恢复码相同。

## 2. 明文载荷（备份前 JSON，format 2）

```json
{
  "format": 2,
  "vault_id": "<uuid>",
  "exported_at": 1797600000000,
  "device_id": "<uuid>",
  "items": [
    {"id": "<uuid>", "issuer": "GitHub", "account": "me@x.com",
     "secret": "<BASE32>", "algorithm": "SHA1", "digits": 6,
     "period": 30, "sort_order": 0,
     "created_at": 1797600000000, "updated_at": 1797600000000}
  ]
}
```

- 不再有 `tier` / `status` / `rev`（高敏取消、不做合并、删除即删除）。
- `secret` 为 Base32 文本（大写，去空格）；`algorithm ∈ {SHA1,SHA256,SHA512}`；`digits ∈ {6,8}`；`period ∈ [15,120]` 整数秒。
- 大小上限：条目 ≤ 2000；容器 ≤ 1 MiB（超出返回 413）。

## 3. 容器（服务端实体，JSON 作为逻辑格式；实现可压缩/二进制）

```json
{
  "format": 2,
  "tier": "L1",                    // 或 "L2"
  "vault_id": "<uuid>",
  "body": { "alg": "AES-256-GCM", "nonce": "<b64 12B>", "ct": "<b64>", "tag": "<b64 16B>" },
  "l2": {                          // 仅 tier=L2 时存在
    "kdf": { "id": "pbkdf2-sha256", "salt": "<b64 16B>", "iter": 600000 },
    "wrapped_dek": { "nonce": "<b64>", "ct": "<b64>", "tag": "<b64>" },
    "verifier": { "nonce": "<b64>", "ct": "<b64>", "tag": "<b64>" },
    "recovery_kdf": { "id": "pbkdf2-sha256", "salt": "<b64 16B>", "iter": 600000 },
    "recovery_wrapped": { "nonce": "<b64>", "ct": "<b64>", "tag": "<b64>" }
  },
  "meta": { "updated_at": 0, "item_count": 0, "device_id": "<uuid>" }   // 非加密元数据（服务端可读）
}
```

- AAD（规范串，UTF-8）：
  - body 加密：`anchorlaw-auth|backup|v2|<tier>|<vault_id>|body`
  - wrapped_dek / recovery_wrapped：`anchorlaw-auth|backup|v2|<tier>|<vault_id>|l2-dek`
  - verifier 明文固定串 `H2FA-VERIFY`（AAD 同上）
- 每次加密随机 nonce 12B；tag 16B；`AES-256-GCM`。
- `meta` 只放非敏感计数/时间/设备 UUID；不放 issuer/account/secret。
- L1 的 `vault_dek` 由服务端 KMS 按 `openid` 托管（不写进容器）；容器 body 用 `vault_dek` 加密。

## 4. 流程

### 4.1 登录 / 会话
1. Account Kit 授权 → 授权码 → 后端换 `openid` + `session_token`（短时，过期可续）。
2. 首次账号：服务端 KMS 生成 `vault_dek`（32B）并可经 TLS 下发客户端（客户端用 HUKS 包裹保存在本地）；后续登录只下发。
3. 客户端记录 `last_account_openid`；登录到不同 openid 且本机非空时，上传前二次确认（D27），默认取消。

### 4.2 上传（手动）
1. 用户点「上传备份」→ 若 L2 已启用且本会话未解锁 → PassphraseSheet（解出 L2_DEK）。
2. 客户端 `GET /v1/backup/meta`：`exists=true` → 13_Backup_Overwrite 确认框（+ 系统身份验证）。
3. `POST /v1/attest/challenge` 取一次性 challenge → HUKS 密钥证明。
4. `PUT /v1/backup`（头 `X-Overwrite: true|false`）→ 服务端校验会话、证明、challenge、容器格式、大小；`exists && !overwrite` → `409 BACKUP_EXISTS`；成功 → `200 {version, updated_at}`。
5. 成功后本机 `last_backup_at` 更新，Toast / 状态显示。

### 4.3 下载（恢复）
- 触发：登录后本机 0 条且 `exists=true` → 自动下载（14_AutoRestore_Toast）；或用户在备份页点「从云端恢复（覆盖本机）」→ 25 确认 + 系统认证。
- `GET /v1/backup/meta` → 若 L2 且无 L2_DEK 会话 → PassphraseSheet（或恢复码输入 30）。
- `GET /v1/backup`（带证明）→ 校验 → 解密 body（L1 用 vault_dek；L2 用解包的 L2_DEK）→ 解析 payload → 写入本地 → 更新 `last_backup_at`。
- 失败：备份损坏/口令错/版本不支持 → 46_RestoreFailed；不改动本机数据。

### 4.4 启用 / 修改 / 关闭 L2
- 启用：20_L2Confirm → 设口令（≥10 位 + 弱口令）→ 生成 salt、L2_DEK、wrap、verifier、恢复码 → 10_RecoveryCode 一次性展示（可截屏）→ 完成。云端现有 L1 仍为 L1，下次上传写成 L2（覆盖确认）。
- 修改：36_L2ChangePassphrase → 解出 L2_DEK → 新 KEK 重包 → 新恢复码（旧作废）。
- 关闭：29 确认（系统认证）→ 输入当前口令 → 丢弃 L2 参数与恢复码；之后上传走 L1；云端现有 L2 在他次覆盖前仍需口令。

### 4.5 删除云端备份
- 备份页「删除云端备份」→ 43 确认 + 系统认证 → `DELETE /v1/backup`（带证明）→ 服务端删除实体与 KMS 密钥（或标记删除）→ 本机条目不受影响。

### 4.6 留痕
- 每次生成转移二维码：本地 append-only 日志（时间、操作、条目数）。不写进业务云备份；由 `BackupExtensionAbility` 仅打包留痕目录进系统云备份。

## 5. 后端 API 草案（CloudFoundationKit 云函数 / 云对象存储）

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | `/v1/session/exchange` | `{authCode}` → `{openid, session_token, expires_in, vault_dek_wrapped_to_device?}` |
| GET | `/v1/backup/meta` | `{exists, tier, updated_at, item_count, format, size}` |
| GET | `/v1/backup` | 返回容器（需认证 + 证明） |
| PUT | `/v1/backup` | 写容器；`X-Overwrite: true|false`；冲突 409 |
| DELETE | `/v1/backup` | 删除实体（需认证 + 证明） |
| POST | `/v1/attest/challenge` | 取一次性 challenge（16–66B Base64，有效期 120s，一次性） |

错误码：`401 UNAUTHENTICATED`、`403 ATTESTATION_FAILED`、`404 NO_BACKUP`、`409 BACKUP_EXISTS`、`413 PAYLOAD_TOO_LARGE`、`422 INVALID_CONTAINER`、`429 RATE_LIMITED`、`503 UNAVAILABLE`。错误体：`{code, message, retryable}`；客户端映射到中文文案（重试/联系支持）。

## 6. 密钥证明（服务端校验）

- 客户端：HUKS 生成/使用带证明能力的密钥，调 HUKS 密钥证明接口取得 X.509 证书链（根 CA → 设备 CA → 设备证书 → 密钥证书）。
- 上传/下载/删除请求携带：证书链 + 本次 challenge + 签名（按 SDK 示例）。
- 服务端：校验证书链到华为根 CA、应用 ID、HUKS 部件、challenge 与缓存一致且未用过、未过期/吊销；失败 → 403。
- 客户端不自行重新实现证书验证；只负责传链。

## 7. 验收用例（摘要）

| # | 用例 | 期望 |
|---|---|---|
| 1 | L1 上传→新设备登录→恢复 | 无口令；条目一致 |
| 2 | L2 上传→新设备恢复 | 需口令；错口令统一报错；恢复码可解 |
| 3 | 云端已有备份→上传 | 409 / 弹出覆盖确认；确认后覆盖成功 |
| 4 | 云端已有备份→本机非空登录 | 不自动下载；24 数据对照 |
| 5 | 云端有备份→本机 0 条登录 | 自动下载（L2 要口令） |
| 6 | 上传失败/离线 | 45 错误态；可重试 |
| 7 | 容器被篡改/AAD 不符 | 解密失败；不写本机 |
| 8 | 证明无效 | 403；无云端改动 |
| 9 | 关闭 L2 后上传 | 写入 L1；旧 L2 需口令直到覆盖 |
| 10 | 删除云端备份 | 需系统认证；本机不变；云端实体删除 |
| 11 | 并发覆盖 | 409；客户端刷新 meta 后再决定 |
| 12 | 留痕 | 只进系统云备份，不进业务备份 |
