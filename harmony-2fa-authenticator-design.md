# 鸿蒙 2FA 验证器（TOTP）设计文档

> ⚠️ 本文件为设计输入 v0.1，**已被 v0.2 取代**：`harmony-2fa-authenticator-design-v0.2.md`（含 D1–D45 决策）。

> 版本 v0.1 · 草案 · 2026-12-19
> 目标平台：HarmonyOS 6.0.0 (API 20) 及以上，ArkTS / ArkUI（Stage 模型）
> 范围：TOTP 验证器 + 系统认证门控 + 分级备份（华为账号/后端 / 可选口令层）
> 状态：设计定稿初版 —— 交给独立工作区继续细化与实现

---

## 1. 目标与非目标

### 1.1 目标

1. **TOTP 验证器**：扫码/手动导入、30 秒码、多算法多位数、倒计时、复制。
2. **启动门控**：每次进入 App 必须通过系统认证（人脸/指纹/锁屏 PIN）；
   **PIN 永远保底**；人脸**只接受 ATL4（最高=支付级）**，达不到就不显示人脸选项。
3. **分级备份**：
   - **L1（默认）**：华为账号 + 后端托管 DEK，用户无需输入任何口令；
   - **L2（可选）**：用户可为某个文件/条目再加一层 **AES-256-GCM + 口令派生 KEK**；
     云端只存密文，连服务端也无法解密。
4. 多备份渠道：华为云（系统云备份 BackupExtensionAbility 或 CloudFoundationKit 云存储）、
   本地导出文件（同一容器格式）。

### 1.2 非目标

- 不做 FIDO2/Passkey 认证器（浏览器 passkey 兼容性问题不在本 App 范围）。
- 不做"通知式批准登录"（无此需求；若做需自建后端 + Push Kit）。
- 不做密码管理器/自动填充（只做 TOTP）。
- 不用 TOTP 口令派生任何加密密钥（"用 PIN/人脸令牌加密"见 §6.3 的说明）。

---

## 2. 术语

| 术语 | 含义 |
|---|---|
| TOTP / HOTP | RFC 6238 / RFC 4226 |
| DEK | 数据加密密钥（32 字节，AES-256-GCM 的密钥） |
| KEK | 密钥加密密钥（口令派生，用于包 DEK） |
| FEK | 文件/条目级加密密钥（可为某敏感条目单独生成） |
| ATL | AuthTrustLevel：ATL1=10000, ATL2=20000, ATL3=30000, ATL4=40000 |
| authToken | UserAuthenticationKit 返回的短时认证凭据（喂给 HUKS 的 `HUKS_TAG_AUTH_TOKEN`） |
| HUKS | 通用密钥库（设备 TEE 密钥） |
| L1 / L2 | 备份保护等级，见 §7 |
| Gate | App 启动/回前台的系统认证门控页面 |

---

## 3. 总体架构

```
┌─────────────────────────────── ArkUI 层 ───────────────────────────────┐
│  GatePage（锁屏/认证页） │ VaultPage（码列表/详情） │ SettingsPage（备份/口令）│
│  AddPage（扫码/手动）   │ RecoveryPage（恢复码显示）│                      │
└───────────────────────────────────────────────────────────────────────┘
                                │
┌───────────────────────────── services（纯逻辑）────────────────────────┐
│ AuthGate        —— UserAuthenticationKit（getAvailableStatus/…）        │
│ TotpEngine      —— HMAC-SHA1/256/512（RFC 6238/4226）                  │
│ VaultStore      —— 加密后的记录读写（RelationalStore/Preferences）      │
│ KeyManager      —— HUKS 设备密钥 / DEK / KEK 派生 / wrap/unwrap        │
│ BackupService   —— L1/L2 容器打包、解包、上传、下载、导入导出           │
│ AccountService  —— Account Kit（华为账号授权） + 向后端换 DEK            │
└───────────────────────────────────────────────────────────────────────┘
                                │
┌────────────────────────────── 存储/系统 ───────────────────────────────┐
│ HUKS：设备主密钥（受用户认证保护）                                       │
│ RelationalStore / Preferences：加密后的 TOTP 记录                        │
│ 云端：CloudFoundationKit（云存储/云函数/云数据库）或系统云备份            │
│ 本地文件：/data/…/files/backup/*.h2fa（导入导出）                       │
└───────────────────────────────────────────────────────────────────────┘
```

---

## 4. 数据模型

### 4.1 TOTP 条目（RelationalStore 表 `totp_items`）

| 字段 | 类型 | 说明 |
|---|---|---|
| id | TEXT PK | UUID，导出/合并的主键 |
| issuer | TEXT | 发行方（`otpauth://` 的 issuer） |
| account | TEXT | 用户名/邮箱 |
| secret_cipher | BLOB | 用 DEK（或 FEK）AES-GCM 加密的 secret 原文 |
| algorithm | TEXT | SHA1(默认)/SHA256/SHA512 |
| digits | INTEGER | 6(默认) / 7 / 8 |
| period | INTEGER | 30(默认) 秒 |
| tier | INTEGER | 1 或 2（是否"高敏，二级加密"） |
| sort_order | INTEGER | 列表排序 |
| status | INTEGER | 0 正常 / 1 已删除（墓碑，用于合并） |
| created_at / updated_at | INTEGER | 毫秒时间戳 |
| rev | INTEGER | 单调版本号（合并冲突判定） |

未加密字段只保留展示与索引所需（issuer/account 等是元数据；可选全部放密文里，只留 id）。
推荐：**issuer/account 也加密**，列表页解出来显示（未认证时列表页本身不可见）。

### 4.2 本地密钥表（Preferences）

| key | 值 |
|---|---|
| `vault_dek_wrapped` | DEK 被 HUKS 设备密钥包裹后的密文（+nonce） |
| `kdf_salt` / `kdf_params` | 口令派生参数（仅 L2 使用） |
| `l2_dek_wrapped` | 被 KEK 包裹的 DEK（L2） |
| `recovery_wrapped` | 被恢复码包裹的 DEK（可选） |
| `gate_last_ok_at` | 最近一次认证通过时间（用于"N 秒免重复"） |
| `device_id` | 备份容器里的设备标识（不含个人信息，随机 UUID） |

---

## 5. 启动门控（AuthGate）

### 5.1 状态机

```
          App 启动 / 回前台
                │
                ▼
           ┌─────────┐   getEnrolledState/getAvailableStatus
           │  LOCKED │◄──────────────────────────────┐
           └────┬────┘                               │
                │ 选择可用的 authType + 目标 ATL      │
                ▼                                   │
        ┌───────────────┐  用户取消 / 失败 / 锁定      │
        │ AUTHENTICATING│────────────────────────────┤
        └───────┬───────┘                           │
                │ SUCCESS（拿到 authToken）           │
                ▼                                   │
          ┌───────────┐   退后台 / 超时 / 手动锁定     │
          │  UNLOCKED │──────────────────────────────┘
          └───────────┘
```

### 5.2 策略（**需求原文**：PIN 保底 → 指纹 → 人脸；人脸必须支付级）

```
候选类型（按优先级）：
  1) FINGERPRINT   条件：getEnrolledState(FINGERPRINT) 已录入
                        且 getAvailableStatus(FINGERPRINT, targetLevel)==SUCCESS
  2) FACE(ATL4)    条件：getEnrolledState(FACE) 已录入
                        且 getAvailableStatus(FACE, ATL4)==SUCCESS
                        （不满足 → FACE 不放进 authType，系统就不显示人脸）
  3) PIN           永远放（锁屏口令是系统自带兜底；ATL4 也不拒绝 PIN）

targetLevel：
   · 默认 ATL4（"支付级"）
   · 若某设备指纹只有 ATL3 → 仍可用，但按"低一级"标记？—— 需求是"人脸必须支付级"，
     指纹/ PIN 不设额外等级门槛；实现上：指纹用 getAvailableStatus(FP, 你的目标等级)
     探可用等级，取设备支持的最高，不强制 ATL4
```

伪代码（ArkTS 风格）：

```ts
import { userAuth } from '@kit.UserAuthenticationKit';

async function chooseAuthTypes(): Promise<userAuth.UserAuthType[]> {
  const types: userAuth.UserAuthType[] = [];
  // 人脸：只接受 ATL4
  try {
    const faceEnrolled = userAuth.getEnrolledState(userAuth.UserAuthType.FACE);
    if (faceEnrolled.credentialCount > 0 &&
        userAuth.getAvailableStatus(userAuth.UserAuthType.FACE,
                                    userAuth.AuthTrustLevel.ATL4) === 0) {
      types.push(userAuth.UserAuthType.FACE);
    }
  } catch (_) {}
  // 指纹
  try {
    const fpEnrolled = userAuth.getEnrolledState(userAuth.UserAuthType.FINGERPRINT);
    if (fpEnrolled.credentialCount > 0) {
      types.push(userAuth.UserAuthType.FINGERPRINT);
    }
  } catch (_) {}
  // PIN 保底
  types.push(userAuth.UserAuthType.PIN);
  return types;
}

const param: userAuth.AuthParam = {
  challenge: randomBytes(32),
  authType: await chooseAuthTypes(),
  authTrustLevel: userAuth.AuthTrustLevel.ATL4,
  userId: 0
};
const widget: userAuth.WidgetParam = { title: '解锁验证器' };
const inst = userAuth.getUserAuthInstance(param, widget);
inst.on('result', (res: userAuth.UserAuthResult) => {
  if (res.result === userAuth.UserAuthResultCode.SUCCESS) {
    unlockVaultWithToken(res.tokenString!);   // → HUKS
  } else { /* 保持 LOCKED */ }
});
inst.start();
```

> `getAvailableStatus` 的返回值/错误码、以及 `UserAuthType` 的具体枚举名以当前 SDK 文档为准；
> 上面是调用序列示意。

### 5.3 解锁后的行为

- 取到 `authToken` → 调 HUKS 用该 token 解 `vault_dek_wrapped` → 得到 DEK → 解密条目 → 显示。
- 退后台/切走：立即置 LOCKED（下次前台重新认证）；可配"N 秒内免重复"。
- 防截屏：`windowStage.getMainWindowSync().setWindowPrivacyMode(true)` 在显示码页面时开启；
  可在 `PageReveal` 类生命周期里恢复。
- 认证失败：**不给任何 TOTP 数据**；接受系统的失败计数与锁定策略。

---

## 6. 本地加密与密钥层次

### 6.1 HUKS 设备密钥（Gate 用）

```
HUKS generateKeyItem(alias = "vault_key", props):
   ALG = AES-256-GCM
   用户认证访问控制：HUKS_TAG_USER_AUTH_TYPE = FACE|FINGERPRINT|PIN
                    + 需要的可信等级（ATL4 等）
                    + HUKS_TAG_KEY_AUTH_ACCESS_TYPE（会话有效/每次询问/新录入失效）
   每次加/解密（解 DEK）时传入 HUKS_TAG_AUTH_TOKEN = authToken
```

要点：**authToken 不是加密密钥**；它是让 HUKS 放行这把密钥的凭据。
密钥永远不出 TEE；App 只拿到密文/明文。

### 6.2 加密参数

| 项 | 值 |
|---|---|
对称算法 | AES-256-GCM |
nonce | 12 字节随机（每份数据唯一） |
tag | 16 字节 |
AAD | `appid|container-version|tier|file-id` 的规范字符串 |
KDF | PBKDF2-HMAC-SHA256，迭代 ≥ 600,000（或 Argon2id m=64MiB,t=3,p=1） |
salt | 16 字节随机 |
随机源 | `cryptoFramework.createRandom()` |

### 6.3 关于"用认证令牌加密"

```
× 把 authToken 当对称密钥去加密备份 —— 不成立：它是短时、本机 TEE 签发的认证凭据
✓ 正确用法：HUKS 密钥的"用户认证访问控制" —— 以 token 为解锁条件；
  密钥用 system TEE 保护，token 只在需要时传入（HUKS_TAG_AUTH_TOKEN）
✓ 云端/跨设备：authToken 不可迁移，不参与备份解密（见 §7）
```

---

## 7. 备份分级（L1 / L2）

### 7.1 等级定义

| 级 | 加密材料 | 用户操作 | 谁能解密 | 跨设备恢复 |
|---|---|---|---|---|
**L1** | DEK 由服务端按华为账号托管（KMS 加壳）；云端文件 = AES-GCM(DEK, payload) | 只需华为账号登录（无口令） | 服务端 + 登录用户 | ✅ |
**L2** | 在 L1 基础之外，DEK 再用 **KEK = KDF(口令)** 包一层 | 首次启要设"隐私口令"；每次解 L2 要输入它 | 只有持口令/恢复码的人 | ✅（换机输口令即可） |

### 7.2 容器格式 v1（`*.h2fa`）

```
Offset  Size  Field
0       5     magic "H2FA1"
5       1     version = 1
6       1     tier (1=L1, 2=L2)
7       1     kdf_id (0=none, 1=PBKDF2-SHA256, 2=Argon2id)
8       2     kdf_param_len (LE)
10      ...   kdf params:  salt[16] + 迭代数 u32 + (argon2: m,t,p)
..     1     wrap_alg (1=AES-256-GCM)
..     12    wrap_nonce
..      32+16 wrap_ct（被包裹的 DEK；L1 = 服务端 KMS 包裹，L2 = KEK 包裹）
..     12    body_nonce
..      4    body_len (LE)
..      ..   ciphertext = AES-256-GCM(DEK, JSON payload)
             AAD = bytes[0 .. body_len 之前的 header]
```

payload 明文 JSON（只在解密后出现）：

```json
{
  "format": 1,
  "exported_at": 1797600000000,
  "device": "random-uuid",
  "accounts": [
    { "id": "uuid", "issuer": "GitHub", "account": "me@x",
      "secret": "BASE32...", "algorithm": "SHA1", "digits": 6,
      "period": 30, "tier": 1, "rev": 3, "updated_at": 1797600000000 }
  ]
}
```

> 文件名用随机串（不含可读信息）；header 中不含 issuer 等明文元数据。

### 7.3 L1 流程（华为账号 + 后端托管 DEK）

```
首登 / 绑定：
  1. Account Kit 拉起华为账号授权 → 拿到授权码 → 后端换 openid/session
  2. 后端生成/取出该账号的 DEK（32B，存云端 KMS/密管），
     用会话密钥（TLS 通道）或公钥封装后下发给客户端
  3. 客户端打包 container(L1) → 上传云存储（自己命名空间/路径 = hash(openid)）
备 份：
  客户端（持 DEK）解本地 vault → 重新加密成 payload → 上传
换机恢复：
  新机登录华为账号 → 后端下发同一 DEK → 拉容器 → 解密
注销：
  本地 DEK 清零；服务端可"删除账号数据"（含 DEK）→ 不可恢复
```

**安全边界（必须写进隐私政策）**：L1 的密钥由服务端托管 → 服务端（你）在原则上能解密。
"别人只拿到云上的文件" ← 解不开（只有密文）。

### 7.4 L2 流程（用户口令）

```
启用：
  · 用户设口令（建议 ≥ 10 字符；输入两遍）
  · 生成 salt（16B）→ KEK = KDF(口令, salt)
  · L2_DEK = 随机 32B（可与 L1 的 DEK 不同，推荐独立）
  · l2_dek_wrapped = AES-GCM(KEK, L2_DEK)
  · verifier = AES-GCM(KEK, "H2FA-VERIFY")  （只用于校验口令是否正确）
  · 一次性显示"恢复码"（建议 16 字节 = 32 hex，或 12 个英文词）：
      recovery_wrapped = AES-GCM(KDF(恢复码), L2_DEK) —— 用户必须抄下
备份：
  · 把选了 L2 的条目（tier=2）打包 → 用 L2_DEK 加密 → container.tier=2
恢复：
  · 用户输口令 → KEK → 试解 verifier → 解 l2_dek_wrapped → 解 payload
  · 口令错 → 不泄露任何内容（统一"口令错误"）
改口令：解 L2_DEK → 新 KEK → 重包 wdek（不重算 body）
忘口令：用恢复码走同一条路；恢复码也丢了 → 数据不可恢复（UI 明示）
```

### 7.5 "只给某些文件单独加密"

- 条目表有 `tier` 列；用户在条目详情里可开关"高敏（二级加密）"。
- 导出/同步时按 tier 拆成两份：
  - `backup-l1.h2fa`（tier=1 的条目）→ 走 L1（无感）
  - `backup-l2.h2fa`（tier=2 的条目）→ 走 L2（要口令）
- 也可以"整库 L2"的开关（此时忽略单条 tier）。
- 云端上两份文件互相独立，L1 的 DEK 解不开 L2 文件。

---

## 8. 华为云 / 系统备份的接入方式

### 方案 A（推荐先做）：系统云备份 (BackupExtensionAbility)

- 继承 `BackupExtensionAbility`，在 `module.json5` 的 `extensionAbilities` 里声明 `type: "backup"`；
- `onBackup()` 把应用自己的数据目录（加密后的容器/DB）打进备份区；`onRestore(bundleVersion)` 把数据取回；
- 用户无需输入任何口令：恢复走系统"华为账号 + 云空间云备份"能力；
- ⚠️ 具体是否端到端加密由系统实现决定（不是 App 能验证的）；
- ⚠️ 备份开关、大小、周期受系统/用户控制；恢复时机在换机向导里。

### 方案 B：自有后端 + 华为云

- `@kit.CloudFoundationKit`（云存储 / 云函数 / 云数据库） + `@kit.AccountKit`；
- 客户端容器加密后上传；DEK 由云函数按账号托管（KMS）。
- 可控性最高；L1 的服务端可解密（与 §7.3 边界一致）。

### 方案 C：本地导出文件

- 同一 `*.h2fa` 格式导出到 `files/` 或用户选择的路径（可用文件选择器）。
- 用户可自行拷到 U 盘/网盘；建议同样走 L2 加密。

> 三种渠道都用**同一个容器格式**；恢复时看 header.tier 决定是否需要口令。

---

## 9. 权限与配置（module.json5 要点）

```jsonc
"requestPermissions": [
  { "name": "ohos.permission.INTERNET" },
  { "name": "ohos.permission.GET_NETWORK_INFO" }
]
"extensionAbilities": [
  { "name": "BackupExtension", "type": "backup",
    "exported": false,
    "metadata": [{ "name": "ohos.extension.backup", "resource": "$profile:backup_config" }] }
]
```

- 剪贴板：复制 TOTP 码用系统剪贴板（注意隐私：复制后 30 秒自动清空可选）。
- 不开相机权限给扫码（Scan Kit 默认由系统扫码界面处理）。
- 窗口隐私：TOTP 页面 `setWindowPrivacyMode(true)` 防截屏。
- 不需要 `ohos.permission.USER_AUTHENTICATION` 之类的权限（userAuth 不需要单独申请，系统弹窗授权）。

---

## 10. 错误处理与边界

| 场景 | 行为 |
|---|---|
系统认证失败/取消 | 停留 LOCKED；不显示任何数据；不记密码 |
系统锁定 | 直接展示系统错误（由 UserAuthenticationKit 返回），不自行重试轰炸 |
时间漂移 | TOTP 校验允许 ±1 步（30s）；显示服务器时间可选；设备时间以系统为准 |
重复导入 | 按 (issuer, account, secret) 去重提示；或保留两条并标"重复" |
合并冲突 | 按 id + rev：高 rev 胜；相同 rev 取 updated_at 新者；墓碑保留 7 天后清 |
备份损坏 | header magic/校验失败 → "损坏，无法导入"，不崩溃 |
L2 口令错 | 统一"口令错误"；记录本地失败次数（防暴力），可用指数退避 |
恢复码遗失 | 不可恢复 → 启用时强提示"请抄下恢复码" |
离线 | 备份队列 pending；TOTP 计算 0 依赖网络 |
华为账号不可用 | L1 暂不可用 → 仍可用本地 + 本地导出（L2） |

---

## 11. 关键 API 清单

| 用途 | API |
|---|---|
用户认证（门控） | `@kit.UserAuthenticationKit` → `userAuth.getAvailableStatus`, `getEnrolledState`, `getUserAuthInstance`, `start`, `on('result')` |
设备密钥 | `@kit.UniversalKeystoreKit`（HUKS）generateKeyItem / initSession / updateSession / finishSession（HUKS_TAG_AUTH_TOKEN） |
对称加密/KDF/随机 | `@kit.CryptoArchitectureKit`（cryptoFramework）：SymmetricCipher(AES-GCM), KDF, Random |
本地数据 | `@kit.ArkData`（relationalStore / preferences） |
扫码 | `@kit.ScanKit`（scanBarcode） |
华为账号 | `@kit.AccountKit`（华为账号登录授权） |
云 | `@kit.CloudFoundationKit`（cloudStorage / cloudFunction / cloudDatabase） |
系统云备份 | `BackupExtensionAbility`（`@kit.CoreFileKit`），`module.json5` extensionAbilities type=backup |
窗口隐私 | `windowStage.getMainWindowSync().setWindowPrivacyMode(true)` |

> 上述模块/方法名以当前 SDK（API 20+）文档为准；建议开工前先做一次 API 可用性小样（hello-world 调通）。

---

## 12. 里程碑

| 阶段 | 内容 | 完成标准 |
|---|---|---|
M1（1–2 周） | TOTP 引擎 + 本地存储 + 扫码/手动导入 + 列表/倒计时 + HUKS 本地加密 | 能离线加减账号、出码正确（对照标准测试向量） |
M2（1 周） | Gate：UserAuthenticationKit，PIN 保底、指纹、人脸只允许 ATL4；隐私模式 | 未认证看不到任何 TOTP 数据；人脸不达标不出选项 |
M3（1–2 周） | 容器格式 + L1（后端/华为账号 DEK）+ 云上传下载 + 换机恢复 | 新机登录同一华为账号可恢复（无口令） |
M4（1 周） | L2 口令层 + 恢复码 + 高敏条目开关 + 本地导出导入 | 云端密文在无口令时无法解；忘记口令可走恢复码 |
M5（1 周） | 打磨：错误处理、合并冲突、测试用例、打包发布 | 全部验收用例通过 |

---

## 13. 验收用例（摘）

| # | 场景 | 期望 |
|---|---|---|
1 | 未认证启动 | 看到 Gate 页，看不到任何 issuer/account/secret |
2 | 只录指纹 + PIN 的设备 | authType 列表无 FACE；指纹/PIN 可用 |
3 | 2D 人脸设备（<ATL4） | 不显示人脸选项，只走指纹/PIN |
4 | ATL4 人脸设备 | 显示人脸；PASS 后进主界面 |
5 | 认证取消 | 停留 Gate 页，可再来 |
6 | 切后台再回来 | 重新要求认证 |
7 | 截图 | 码页面被拒绝/黑屏（隐私模式） |
8 | 本地导出 L1 文件 | header.tier=1、无明文 issuer |
9 | 本地导出 L2 文件 | 无口令解不开；有口令可解 |
10 | 换机（L1） | 华为账号登录 → 恢复，无需口令 |
11 | 换机（L2） | 口令或恢复码正确 → 恢复 |
12 | 口令错 | 统一报错，不入内容 |
13 | TOTP 标准向量 | RFC 4226/6238 样例全部通过 |
14 | 备份损坏 | 明确报错，不崩溃 |

---

## 14. 待确认 / 风险

```
1. 目标设备（Mate 60）是否支持 FACE ATL4 —— 用 getAvailableStatus(FACE, ATL4) 实测
2. 是否接受"L1 由服务端持有 DEK"（隐私政策写明）；若是，选用 A 还是 B 渠道
3. 华为云/AGC 的账号与配额（云函数/云存储/账号服务）
4. BackupExtensionAbility 在目标系统版本的备份/恢复行为（哪些数据类型会被备份）
5. 应用市场审核：验证器/密钥类应用的说明与资质
6. HUKS 用户认证访问控制的 tag 组合需按 API 版本核对（HUKS_TAG_USER_AUTH_TYPE /
   HUKS_TAG_AUTH_ACCESS_TYPE / HUKS_TAG_AUTH_TIMEOUT / HUKS_TAG_AUTH_TOKEN）
7. 若后续要做"FIDO2/Passkey 认证器"：系统不对外开放该角色，本期不做
```

---

## 附：备份等级一句话

```
L1 = 华为账号替我保管密钥（无感、云文件是密文、但服务端能解）
L2 = 在 L1 之上再用只有我知道的口令包一层（服务端也解不开，忘口令=丢，除非有恢复码）
```
