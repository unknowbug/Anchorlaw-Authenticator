---
id: migration-format-v0.1
kind: spec
status: draft
created: 2026-12-19
owner: lead
scope: 迁移二维码格式规范（Google 迁移码 + 单条 otpauth://）与真机验证方案
---

# 迁移二维码格式规范 v0.1（草案）

## 0. 原则

- V1 不提供本地文件导出；迁移只走二维码。
- 两种码：
  1. **批量迁移码**：Google 兼容 `otpauth-migration://offline?data=...`（只含 TOTP、6/8 位；Google 侧按 30 秒解）。
  2. **单条 `otpauth://` 码**：给 Microsoft Authenticator 等只认单条码的验证器（用 P1 画板，本轮不实现 UI）。
- 不预先剔除不兼容条目、不弹不兼容窗（已定 D24）：在二维码页提示「导入后请在新旧设备上核对同一账户的验证码是否一致；不一致则该条目迁移失败」。
- 生成前：强制**系统 PIN 认证**（UserAuthType.PIN）；显示前：`setWindowPrivacyMode(true)` 成功后才渲染；订阅 `dlpAntiPeep`（窥视 → 26 蒙层「二维码已隐藏，请确认安全后再查看。」）；不做 30 秒自动关闭；离开页面/切后台/锁屏即清除；不落盘、不进剪贴板、不写日志；每次生成记一条导出留痕（34）。

## 1. Google 迁移码格式（社区逆向的事实标准）

URI：`otpauth-migration://offline?data=<urlencode(base64(protobuf))>`

```protobuf
message MigrationPayload {
  repeated OtpParameters otp_parameters = 1;
  int32 version = 2;       // = 1
  int32 batch_size = 3;    // 本次导出的二维码总数
  int32 batch_index = 4;   // 0-based 当前索引
  int32 batch_id = 5;      // 本次导出会话随机 id
}
message OtpParameters {
  bytes secret = 1;        // Base32 解码后的原始字节
  string name = 2;         // "issuer:account"（issuer 为空则仅 account）
  string issuer = 3;       // 发行方
  Algorithm algorithm = 4; // 1=SHA1 2=SHA256 3=SHA512 4=MD5(不支持)
  DigitCount digits = 5;   // 1=6 位 2=8 位
  OtpType type = 6;        // 1=HOTP 2=TOTP
  int64 counter = 7;       // 仅 HOTP；TOTP 填 0
}
```

### 1.1 写入规则（我们生成）
- 只导出 TOTP；algorithm 仅 1/2/3；digits 仅 6/8；secret 做 Base32 解码得到 bytes。
- `issuer` 填发行方，`name` 用 `issuer:account`（account 为空时用 `issuer`；issuer 为空时用 `account`）。
- **批次**：建议每码最多 10 个条目（可配置常量 `MAX_ITEMS_PER_QR = 10`）；`batch_size = ceil(N/10)`，`batch_index` 0 起，`batch_id` 为本次导出随机 uint32；每码一屏（16_Transfer_QR 显示「第 i / n 个二维码 · 共 N 个条目」）。
- `version = 1`。
- `period` 无对应字段：所有条目按原值写入，Google/其他端会按 30 秒显示；不一致由页内提示 + 用户核对兜底（已定 D24）。
- 9 位以上的加密凭据无需处理；items 多的按批次顺序排列（sort_order 顺序）。
- 编码：protobuf 序列化 → 标准 base64 → URL encode（`+` `/` `=` 百分号编码）→ `data=`。

### 1.2 解析规则（导入）
1. 只接受 scheme `otpauth-migration://offline?data=...`（`otpauth://` 单条另见 §2）。
2. base64 解码后限制字节数（建议 ≤ 64 KiB）；protobuf 严格解析；未知字段忽略、字段越界一律拒绝（不崩溃）。
3. 校验 version ∈ {1}；batch_size ≥ 1、0 ≤ batch_index < batch_size。
4. 逐条：
   - type=2 (TOTP) 接受；type=1 (HOTP) 跳过并计数；未知 type 跳过。
   - algorithm ∈ {1,2,3} 接受；MD5/未知跳过。
   - digits ∈ {1,2}（6/8 位）接受；其他跳过。
   - secret 字节 1–64，非空；issuer ≤ 64 字符、name ≤ 128 字符；超限跳过。
   - period 默认 30（格式无 period）。
5. 导入前：17_Transfer_Import 预览（valid 条目清单 + skipped 计数 + 原因）；用户确认后才写入本地；不自动合并、不去重（允许重复，用户自行删除）。
6. 解析失败/畸形 → 48_ImportFailed（「不是有效的转移二维码，或内容已损坏」），不改数据、不崩溃。

### 1.3 批次导入
- 多二维码场景：每张码导入后暂存本批次结果，按 batch_id 归并；提示还剩几张（不强制一次扫完）；同一 batch_id 重复码去重或提示已导入。

## 2. 单条 `otpauth://` 二维码（P1 UI，本轮先定格式）
- `otpauth://totp/<label>?secret=<BASE32>&issuer=<issuer>&algorithm=SHA1|SHA256|SHA512&digits=6|8&period=30`
- label = `issuer:account`（URL 编码）；`issuer` 参数同时给出；缺省参数按 RFC 默认（SHA1/6 位/30 秒）。
- 用于单条迁移到 Microsoft Authenticator / 其他标准验证器；我们的扫码器同时接受 `otpauth://totp/...`（生成/解析共用 codec）。

## 3. 组件与接口（建议命名）

| 组件 | 职责 |
|---|---|
| `OtpAuthUri` | `parse(uri): OtpAddParam` / `format(param): string`；校验 scheme/host/参数/长度 |
| `MigrationPayload` | protobuf 编解码（可手写最小 protobuf，不引第三方库）；`encode(batch): Uint8Array` / `decode(bytes): MigrationBatch` |
| `MigrationBatchBuilder` | 条目 → 分批（MAX_ITEMS_PER_QR）→ 二维码字符串数组；`batch_id` 随机 |
| `TransferQrScreen` | 展示：PIN 认证 → privacyMode 开启成功 → 渲染 QR（Canvas）→ 订阅 dlpAntiPeep → 审计 |
| `TransferImport` | 扫码/相册 → 解析 → 预览 → 确认写入 |
| `ExportAuditLog` | append-only（时间、操作、条目数）；随系统云备份同步 |

## 4. 真机验证清单（用当前版 Google Authenticator 实测）

| # | 场景 | 期望 |
|---|---|---|
| 1 | 我们生成 → Google 扫 | Google 能识别并生成码；6 位 SHA1 正确（与我们算出的码一致） |
| 2 | 我们生成（SHA256/6 位、SHA512/8 位） | Google 算出的码一致 |
| 3 | 我们生成 ≤10 条 1 码；>10 条多码 | batch 1/2、2/2 显示和可扫；全部导入 |
| 4 | 中文/含空格/含冒号的 issuer/account | 名称正确、码正确 |
| 5 | 非 30 秒周期条目（如 60s） | 导入后码不一致 → 页内提示的核对流程能发现 |
| 6 | Google「Transfer accounts → Export」→ 我们扫 | 全部条目正确解析；HOTP/不支持项跳过并统计 |
| 7 | 重复条目 | 允许重复导入（不自动去重） |
| 8 | 畸形 data / 截断的 base64 / 超大 payload | 被拒绝、不崩溃、不改数据 |
| 9 | 导出时截屏/录屏 | 系统隐私模式拒绝；多任务卡片蒙层 |
| 10 | 他人窥视 | dlpAntiPeep HIDE → 26 蒙层 |
| 11 | 相册选择二维码图 | 本地解码成功（与扫码一致） |

> 注：该格式为社区逆向事实标准（参考 qistoph/otp_export，最后代码推送 2024-01-16；PyPI `otpa` 0.0.3 / 2026-11-02），非 Google 官方稳定规范；验证结果落盘 `.investigations/` 并在版本说明标注。

## 5. 验收用例
- 6/8 位、SHA1/256/512 的 TOTP 向量：生成码与 RFC 4226/6238 参考一致（在引擎测试覆盖）。
- 迁移码单/多批编解码往返测试；字段缺失/非法值拒绝测试；HOTP 跳过测试。
- 二维码页安全：PIN 门槛（仅 PIN）、privacyMode 成功后才渲染、防窥蒙层、离开清码、无落盘/剪贴板/日志、留痕记录。
