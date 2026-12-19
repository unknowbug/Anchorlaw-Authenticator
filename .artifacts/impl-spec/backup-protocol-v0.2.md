---
id: backup-protocol-v0.2
kind: spec
status: candidate
created: 2026-12-19
owner: lead
supersedes: backup-protocol-v0.1.md
scope: 云备份协议 + 后端接口方案（修订版，处理 review-002 B6–B8 / S1–S9 / S15–S18）
---

# 云备份协议与后端规范 v0.2（草案）

## 0. 原则（与 D1–D45 一致）

- 每个华为账号只保留**一份**云端备份实体（有版本号，并发写需 CAS）。
- **从不自动上传**；用户手动「上传备份」；已有备份 → 警告 + 确认覆盖（覆盖 + 首次上传的区别见 §4.2）。
- 自动下载只在「本机 0 条 + 已登录 + 云端有备份」时发生（D10，无确认框）。
- L2 = 整库云端备份加密（全库 L2 或全库 L1，不做部分）；本地存储不受 L2 影响。
- **云端操作需二次确认 + 系统身份验证（D40）**：覆盖上传（仅在已有备份时）、用云端覆盖本机（手动路径）、删除云端备份。首次上传（云端无备份）无需认证；空库自动下载无确认。
- 关闭/启用 L2：确认框 + 口令验证（**不含系统认证**，D40 清单不含它）。
- 导出留痕只进系统云备份，不进业务云备份。
- V1 不合并；重复条目允许；删除即删除。

## 1. 密钥层次（local_dek 与 L1 备份密钥分离）

| 名称 | 生成 | 存储 | 用途 |
|---|---|---|---|
| `vault_id` | 首次初始化（本地）随机 UUID；恢复时采用云端 payload 的 `vault_id` | 本地 + payload | 备份/容器标识 |
| `local_dek` | 本机首次初始化随机 32B（**离线可用，不依赖登录**） | 本地：HUKS `vault_key`（AES-256-GCM，用户认证访问控制）包裹 | 只用在本机条目加密（AES-256-GCM）；退出登录保留，清空本机才删 |
| `backup_dek_L1` | 服务端 KMS 按 `openid` 生成/托管（32B） | 服务端 KMS；客户端在登录会话中经 TLS 取用（可只放内存，不持久化） | 只用于 L1 云端备份 body 加密（经 HKDF 派生 per-upload 子密钥） |
| `L2_DEK` | 客户端启用 L2 时随机 32B | 仅以 wrapped 形态存本地 `l2_state` + 云端容器；明文只在内存（会话到锁屏/退后台） | 只用于 L2 云端备份 body 加密（经 HKDF 派生 per-upload 子密钥） |
| `KEK` | `PBKDF2-HMAC-SHA256(passphrase_norm, salt 16B, iter ≥ 600000, 32B)` | 不落盘 | 包裹/解包 `L2_DEK`；算 verifier |
| `recovery_code` | 16 字节随机 → 32 hex（4×8 分组），一次性展示 | 用户抄写；不存明文 | 丢失口令时解包 `L2_DEK` |
| `recovery_KEK` | `PBKDF2-HMAC-SHA256(recovery_norm, salt2 16B, iter ≥ 600000, 32B)` | 不落盘 | 包裹/解包 `recovery_wrapped` |

口令 / 恢复码归一化与规则：
- 口令：UTF-8、NFKC 归一化；长度 10–128 个字符；拒绝全同字符、连续数字/字母、常见弱口令（内置 Top-1000 短黑名单）、与恢复码相同。每次修改口令或重生成恢复码都生成新 16B salt。
- 恢复码：32 hex，输入时忽略空格与连字符、大小写不敏感（统一转大写后解码）。
- 退避：连续失败 5 次起 30s，之后逐次翻倍，上限 5min；计数落盘、跨重启保持；清空本机或成功解锁后复位。

## 2. 明文载荷（format 2）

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

- 无 `tier/status/rev`。字段范围：issuer ≤64 字符（UTF-8 ≤256 字节）、account ≤128 字符（UTF-8 ≤512 字节）、secret 合法 Base32；algorithm ∈ {SHA1,SHA256,SHA512}；digits ∈ {6,8}；period ∈ [15,120]；items ≤ 2000；容器 ≤ 1 MiB。
- 本机条目加解密：AES-256-GCM(`local_dek`)，每条独立 12B nonce，AAD = `anchorlaw-auth|item|2|<vault_id>|<item_id>`。

## 3. 容器（服务端实体 JSON；实现可压缩/二进制）

```json
{
  "format": 2,
  "tier": "L1",
  "vault_id": "<uuid>",
  "body": { "alg": "AES-256-GCM", "hkdf": "HKDF-SHA256",
            "salt": "<b64 16B>", "nonce": "<b64 12B>", "ct": "<b64>", "tag": "<b64 16B>" },
  "l2": {  // 仅 tier=L2
    "kdf": { "id": "pbkdf2-sha256", "salt": "<b64 16B>", "iter": 600000 },
    "wrapped_dek": { "nonce": "<b64>", "ct": "<b64>", "tag": "<b64>" },
    "verifier": { "nonce": "<b64>", "ct": "<b64>", "tag": "<b64>" },
    "recovery_kdf": { "id": "pbkdf2-sha256", "salt": "<b64 16B>", "iter": 600000 },
    "recovery_wrapped": { "nonce": "<b64>", "ct": "<b64>", "tag": "<b64>" }
  },
  "meta": { "updated_at": 0, "item_count": 0, "device_id": "<uuid>" }
}
```

**每次上传的子密钥**：`subkey = HKDF-SHA256(ikm = backup_dek_L1 或 L2_DEK, salt = body.salt(16B 随机), info = "h2fa-backup-v2-content", len=32)`；每个容器新 salt + 新 nonce；同一 upload 重试复用同一密文，不重新随机化。单密钥加密次数 ≤ 2^32 且每次上传必换 subkey。`ct` 解出的是 §2 的 JSON UTF-8 字节。

**AAD（规范串，UTF-8；字段域分离）**：

| 加密对象 | AAD |
|---|---|
| body | `anchorlaw-auth\|backup\|2\|<tier>\|<vault_id>\|body\|<base64(body.salt)>`（base64 为 RFC 4648 标准编码，含 padding） |
| wrapped_dek | `anchorlaw-auth\|backup\|2\|L2\|<vault_id>\|l2-dek\|<kdf.id>\|<kdf.salt_b64>\|<kdf.iter>` |
| recovery_wrapped | `anchorlaw-auth\|backup\|2\|L2\|<vault_id>\|l2-recovery\|<recovery_kdf.id>\|<recovery_kdf.salt_b64>\|<recovery_kdf.iter>` |
| verifier | `anchorlaw-auth\|backup\|2\|L2\|<vault_id>\|l2-verifier`；用 KEK 加密明文 `H2FA-VERIFY`，验证时解密比对 |

（`openid` 不入 AAD：L2 可在未登录时启用；服务端按会话里的 openid 隔离实体。）

## 4. 流程

### 4.1 初始化 / 登录 / 会话
- 本机首次初始化（**不需要登录**）：生成 `vault_id`、`local_dek`，用 HUKS `vault_key` 包裹存本地。
- Account Kit 授权（授权码一次性、绑定 PKCE/state）→ `POST /v1/session/exchange` → `{openid, session_token, expires_in, refresh_token}`；后续 `POST /v1/session/refresh`。会话过期 → 401 `session_expired` → 重新登录。
- 首次账号：服务端 KMS 生成 `backup_dek_L1` 并托管（客户端登录会话中取用，仅内存）。
- 客户端记录 `last_account_openid`；换账号且本机非空 → 上传前二次确认（D27），默认取消。
- 退出登录：`POST /v1/session/logout`（服务端撤销会话）→ 清客户端会话与内存副本；**`local_dek` 与本机条目保留**（D27）；不删云端备份。

### 4.2 上传（手动）
1. 用户点「上传备份」；L2 且本会话未解锁 → PassphraseSheet 解出 L2_DEK。
2. `GET /v1/backup/meta` → `{exists, version, tier, updated_at, item_count, format, size}`。
3. 已是**本机有数据 + 云端有数据**且非覆盖路径 → 24 数据对照。
4. `exists=true` → 13 确认覆盖 + **系统身份验证**；`exists=false` → 首次上传（无认证）。
5. `POST /v1/attest/challenge` `{operation:"upload", request_hash: sha256(container)}` → `{challenge, expires_in}`。
6. `PUT /v1/backup`：首次 `If-None-Match: *`；覆盖 `If-Match: <version>`；`Idempotency-Key: <uuid>`；携带证明。版本不符 → 409 `VERSION_MISMATCH`（无改动）→ 刷新 meta，重新展示确认。
7. 成功 → 更新 `last_backup_at`；失败 → 45 上传失败（可重试）。

### 4.3 下载 / 恢复
- 自动路径（D10）：登录后本机 0 条且 meta.exists → 直接下载；L2 需口令/恢复码。
- 手动路径：备份页「从云端恢复（覆盖本机）」→ 25 确认 + 系统身份验证。
- `GET /v1/backup`（带证明）→ 校验容器 → L1 用 backup_dek_L1 派生 subkey 解密；L2 先 PASS（verifier）→ 解包 L2_DEK → 派生 subkey 解密 body → 校验 payload（§2 范围）→ **用 local_dek 重新加密写入本地**（事务：临时库 → 原子替换；失败不触碰现有数据）→ 采用 payload 的 `vault_id` → 更新 `last_backup_at`。
- 失败（口令错/损坏/版本不支持）→ 46 恢复失败，不改本机。

### 4.4 L2 启用 / 修改 / 关闭
- **启用**（可离线）：20 确认 → 09 设口令（≥10 + 弱口令）→ 生成 salt、L2_DEK、wrapped_dek、verifier、恢复码 → 生成 `recovery_kdf`/`recovery_wrapped` → 写本地 `l2_state`（仅 wrapped 形态 + kdf 参数；明文 L2_DEK 只内存）→ 10 展示恢复码（可截屏）→ 完成。若已登录且有云端备份：提示「下次上传将覆盖并标记为 L2」，提供「立即上传（覆盖）」（走 13 + 系统认证）；未上传前云端仍为 L1/L2 旧态。
- **修改**：36 → 输入当前口令（验 verifier）→ 新口令新 salt 重包 L2_DEK → 生成新恢复码（旧作废）→ 展示；**新口令/新恢复码只对之后上传的备份生效，云端已有 L2 备份仍由旧口令/旧恢复码保护** → 提示立即上传覆盖（13 + 系统认证）。
- **关闭**：29 确认（**无系统认证**）→ 输入当前口令（验 verifier；通过即解出 L2_DEK）→ 丢弃本地 `l2_state` 与恢复码 → 提示「云端现有 L2 备份在下次覆盖前仍需口令」并提供「立即上传为 L1（覆盖云端）」（13 + 系统认证）。关闭后上传写 L1。
- 解锁会话：L2_DEK 明文仅内存，锁屏/退后台清除（D22）。

### 4.5 删除云端备份
- 备份页「删除云端备份」→ 43 确认 + 系统身份验证 → `DELETE /v1/backup`（带证明 + Idempotency-Key）→ 成功删实体（含 KMS 派生物）→ 本机不受影响。

### 4.6 留痕
- 每次生成转移二维码：本地 append-only 日志；由 BackupExtensionAbility 打包进系统云备份（仅留痕目录），不进业务云备份。

## 5. 后端 API

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | `/v1/session/exchange` | `{authCode, code_verifier?, state}` → `{openid, session_token, refresh_token, expires_in}`；authCode 一次性、绑定 PKCE/state |
| POST | `/v1/session/refresh` | `{refresh_token}` → 新 session |
| POST | `/v1/session/logout` | 撤销会话（需认证） |
| GET | `/v1/backup/meta` | `{exists, version, tier, updated_at, item_count, format, size}`（需认证） |
| GET | `/v1/backup` | 返回容器（需认证 + 证明） |
| PUT | `/v1/backup` | 写容器：首次 `If-None-Match: *`；覆盖 `If-Match: <version>`；`Idempotency-Key`；携带证明 |
| DELETE | `/v1/backup` | 删除实体（需认证 + 证明 + Idempotency-Key） |
| POST | `/v1/attest/challenge` | 需认证；`{operation: upload|download|delete, request_hash}` → `{challenge(32B b64), expires_in: 120}`；存储键 `(session_id, openid, operation, request_hash)`，一次性。`request_hash` = SHA-256(请求体原始字节)；GET/DELETE 无请求体 → SHA-256(空串) |

错误码：`400 BAD_REQUEST`、`401 UNAUTHENTICATED(session_expired)`、`403 ATTESTATION_FAILED`、`404 NO_BACKUP`、`409 BACKUP_EXISTS` / `409 VERSION_MISMATCH`、`413 PAYLOAD_TOO_LARGE`、`422 INVALID_CONTAINER` / `422 UNSUPPORTED_FORMAT`、`429 RATE_LIMITED(retry_after)`、`503 UNAVAILABLE`。响应 `{code, message, retryable}`。会话过期 → 重新登录；格式未知 → 拒绝且不改本地数据；最低客户端版本不足 → 提示升级。

## 6. 密钥证明（服务端校验）

- 客户端：HUKS 密钥证明（离线/在线，按 SDK 实际 API）取 X.509 证书链（根 CA → 设备 CA → 设备证书 → 密钥证书），签名对象 `challenge | method | path | sha256(body)`。
- 请求带：证书链 + challenge + 签名。
- 服务端：校验链到华为根 CA、应用 ID、HUKS 部件、密钥用途、有效期/吊销；challenge 与 `(session_id, openid, operation, request_hash)` 匹配、未过期、未用过 → 用后删除；失败统一 `403 ATTESTATION_FAILED`。
- challenge 端点必须要求会话认证。

## 7. 验收用例（摘要）

| # | 用例 | 期望 |
|---|---|---|
| 1 | 离线首次初始化（未登录）→ 添加条目 | local_dek 本机生成；可加密落盘；不依赖网络 |
| 2 | L1 上传 → 新设备登录 → 恢复 | 无口令；条目一致；本地用 local_dek 重加密 |
| 3 | L2 上传 → 新设备恢复 | 需口令；错口令统一报错；恢复码可解 |
| 4 | 云端已有备份 → 上传 | 13 确认 + 系统认证；`If-Match` 版本；成功后覆盖 |
| 5 | 并发覆盖（版本不符） | 409 VERSION_MISMATCH；无改动；刷新 meta 重新确认 |
| 6 | 云端有备份 + 本机非空登录 | 不自动下载；24 数据对照 |
| 7 | 云端有备份 + 本机 0 条登录 | 自动下载（L2 要口令），无确认 |
| 8 | 上传失败/离线 | 45 错误态；可重试（同 Idempotency-Key 不重复写） |
| 9 | 容器被篡改 / AAD 不匹配 / KDF 参数被换 | 解密失败；不写本机 |
| 10 | 证明 challenge 过期/重放/绑定不符 | 403；无云端改动 |
| 11 | 关闭 L2 | 仅确认框 + 口令（无系统认证）；之后上传 L1；旧 L2 备份在覆盖前仍需口令；恢复码作废 |
| 12 | 启用 L2 未上传 | 提示云端仍为旧态；引导立即上传 |
| 13 | 删除云端备份 | 确认 + 系统认证；本机不变 |
| 14 | 退出登录 | 清会话；本机条目照常可用；云端备份保留 |
| 15 | 留痕 | 只进系统云备份，不进业务备份 |
