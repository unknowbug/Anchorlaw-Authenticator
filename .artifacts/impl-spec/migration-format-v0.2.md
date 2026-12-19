---
id: migration-format-v0.2
kind: spec
status: candidate
created: 2026-12-19
owner: lead
supersedes: migration-format-v0.1.md
scope: 迁移二维码格式规范（Google 迁移码 + 单条 otpauth://）与真机验证方案（修订版）
---

# 迁移二维码格式规范 v0.2（草案）

## 0. 原则（D24 / D44 / D13 / D14）

- V1 不提供本地文件导出；迁移只走二维码。
- **批量迁移码**：Google 兼容 `otpauth-migration://offline?data=...`（TOTP、6/8 位、SHA1/256/512；Google 侧按 30 秒解）。
- **单条 `otpauth://`**：扫码导入属于 V1（直接添加，D44）；生成单条 `otpauth://` 二维码的展示页为 P1（v1 不做）。
- 生成前不预检、不阻断、不剔除不兼容条目（D24）；在二维码页提示「导入后请在新旧设备上核对同一账户的验证码是否一致；不一致则该条目迁移失败」。
- 批量迁移码导入走 17_Transfer_Import 预览确认；单条 otpauth:// 扫码直接添加（不弹确认）。不查重（D44）。
- 生成前强制系统 PIN；显示前 `setWindowPrivacyMode(true)` 成功后才渲染；订阅 dlpAntiPeep（HIDE → 26 蒙层）；不做 30 秒自动关闭；离开/切后台/锁屏即清；不落盘、不进剪贴板、不写日志；每次生成记导出留痕。

## 1. Google 迁移码格式

URI：`otpauth-migration://offline?data=<urlencode(base64(protobuf))>`

```protobuf
message MigrationPayload {
  repeated OtpParameters otp_parameters = 1;
  int32 version = 2;       // = 1
  int32 batch_size = 3;
  int32 batch_index = 4;   // 0-based
  int32 batch_id = 5;
}
message OtpParameters {
  bytes secret = 1;
  string name = 2;         // "issuer:account"
  string issuer = 3;
  int32 algorithm = 4;     // 1 SHA1, 2 SHA256, 3 SHA512, 4 MD5(不支持)
  int32 digits = 5;        // 1 SIX, 2 EIGHT
  int32 type = 6;          // 1 HOTP, 2 TOTP
  int64 counter = 7;       // TOTP 填 0
}
```

### 1.1 写入规则（我们生成）
- 仅导出 TOTP 条目；algorithm ∈ {1,2,3}；digits ∈ {1,2}；secret = Base32 解码后的 bytes。
- `issuer` 填发行方；`name` = `issuer:account`（account 为空用 issuer；issuer 为空用 account；都空用 "account" 占位）。
- 分批：`MAX_ITEMS_PER_QR = 10`；`batch_size = ceil(N/10)`，`batch_index` 0 起，`batch_id` 为本次导出随机 uint32；每屏一码。
- `version = 1`；所有条目按 sort_order 顺序。
- `period` 无字段：条目原样写入；非 30 秒周期在 Google 侧会得到不一致的码 → 由页内提示 + 用户核对兜底（D24）。
- 编码：protobuf → 标准 base64 → URL encode（`+` `/` `=` 百分号编码）→ `data=`。
- 不导出：长度/字段超过 §1.2 上限的条目（跳过并计数），未知类型条目（跳过并计数）。不输出 9 位以上或其他非 TOTP 类型（本 App 不产生）。

### 1.2 解析规则（分层拒绝 / 跳过）

| 层级 | 规则 | 处置 |
|---|---|---|
| 输入 | URI scheme 必须是 `otpauth-migration://`，host `offline`，只有一个 `data` 参数；输入字符串长度 ≤ 96 KiB（先做前置检查） | 违反 → 整码拒绝（48） |
| 解码 | base64 解码后 ≤ 64 KiB；protobuf 结构解析 | 违反/不能解析 → 整码拒绝（48） |
| 顶层 | `version` 必须为 1；`batch_size` ∈ [1,1000]；`batch_index` ∈ [0,batch_size)；`batch_id` 任意 uint32；单码 `otp_parameters` 数 ≤ 2000 | 违反 → 整码拒绝（48） |
| 编码层 | protobuf varint ≤ 10 字节；字段号 > 0；wire type 仅 0/1/2/5；长度前缀 ≤ 剩余字节 | 违反 → 整码拒绝（48） |
| 条目级 | type 必须 TOTP(2)（HOTP 跳过并计数）；algorithm ∈ {1,2,3}（4/未知跳过）；digits ∈ {1,2}（其他跳过）；secret 1–64 字节且非空；issuer ≤64 字符（UTF-8 ≤256 字节）；name ≤128 字符（UTF-8 ≤512 字节） | 违反 → 跳过该条并计数（原因记入预览） |
| 汇总 | valid 条目 + skipped（含原因计数） | 预览展示，用户确认后写入 |

- 未知字段号忽略；singular 字段重复出现时取首个；`otp_parameters`（field 1）是 repeated，**按出现顺序全部合并**（不丢弃）；未知枚举值按“跳过该条”处理（不崩溃）。
- 批量导入：17 预览 → 确认 → 写入；不查重（允许重复条目）。

### 1.3 批次生命周期
- 暂存只在内存：最多 10 个 `batch_id`、合计 ≤ 2000 条；含 secret 的中间态绝不落盘/日志；超过上限 → 丢弃最旧批次并提示。
- 锁屏/切后台/退出账号/清空本机/应用重启 → 清空暂存。
- 同一 `(batch_id, batch_index)` 重复扫描 → 忽略并提示「该二维码已导入」。
- 批次状态不进入任何备份/容器。

## 2. 单条 `otpauth://`

- 形式：`otpauth://totp/<label>?secret=<BASE32>&issuer=<issuer>&algorithm=SHA1|SHA256|SHA512&digits=6|8&period=30`
- 解析：scheme 仅 `otpauth`；host 仅 `totp`（`hotp` 拒绝并提示「仅支持 TOTP」）；label 百分号解码；`issuer` 参数优先于 label 前缀；拒绝重复 query 参数；secret 严格 Base32（去空格、大写）；digits 仅 6/8（7 → 「暂不支持 7 位验证码」）；period 为 15–120 整数（越界拒绝）；issuer ≤64 字符（UTF-8 ≤256 字节）、label ≤128 字符（UTF-8 ≤512 字节）；缺省参数按 RFC：SHA1 / 6 位 / 30 秒。
- 与迁移码共用条目校验函数；V1 只做解析/导入（扫码直接添加），生成单条二维码的 UI 为 P1。

## 3. 组件与接口（建议命名）

| 组件 | 职责 |
|---|---|
| `OtpAuthUri` | `parse(uri): OtpAddParam` / `format(param): string` |
| `MigrationPayload` | 最小 protobuf 编解码；`encode(batch): Uint8Array` / `decode(bytes): MigrationBatch` |
| `MigrationBatchBuilder` | 条目 → 分批（10/码）→ 二维码字符串数组 |
| `TransferQrScreen` | PIN 认证 → 隐私模式成功 → 渲染 QR → dlpAntiPeep → 导出留痕 |
| `TransferImport` | 扫码/相册 → 解析 → 17 预览 → 确认写入（内存批次） |
| `ExportAuditLog` | append-only；随系统云备份同步 |

## 4. 真机验证清单（当前版 Google Authenticator）

| # | 场景 | 期望 |
|---|---|---|
| 1 | 我们生成 → Google 扫 | 识别并生成码；6 位 SHA1 与我们一致 |
| 2 | SHA256/6 位、SHA512/8 位 | 码一致 |
| 3 | ≤10 条 1 码；>10 条多码（batch 1/2、2/2） | 全部导入 |
| 4 | 中文/空格/冒号的 issuer/account | 名称正确、码正确 |
| 5 | 非 30 秒周期（60s） | 导入后码不一致 → 页内提示的核对流程可发现 |
| 6 | Google「Transfer accounts → Export」→ 我们扫 | 全部解析；HOTP/不支持项跳过并统计 |
| 7 | 重复条目 | 允许重复 |
| 8 | 畸形 data / 截断 base64 / 超大 payload | 48 拒绝、不崩溃、不改数据 |
| 9 | 导出时截屏/录屏 | 系统隐私模式拒绝；多任务蒙层 |
| 10 | 他人窥视 | dlpAntiPeep HIDE → 26 蒙层 |
| 11 | 相册选择二维码图 | 本地解码成功 |

> 格式为社区逆向事实标准（参考 qistoph/otp_export，最后代码推送 2024-01-16；PyPI `otpa` 0.0.3 / 2026-11-02），非 Google 官方稳定规范；结果落盘 `.investigations/`。

## 5. 验收用例
- 编解码往返：单/多批；字段缺失/非法值；HOTP 跳过；未知字段忽略。
- 解析上限：超长输入、protobuf 越界、batch 越界、条目超限 → 对应层级拒绝/跳过。
- 批次生命周期：内存暂存、上限、重复码、锁屏清理。
- 二维码页安全：仅 PIN 门槛、privacyMode 成功后才渲染、防窥蒙层、离开清码、无落盘/剪贴板/日志、留痕记录。
