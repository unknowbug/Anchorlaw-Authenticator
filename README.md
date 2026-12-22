# AA验证器（Anchorlaw-Authenticator）

**开源 · 全免费 · 无广告** 的 HarmonyOS TOTP 双因素验证器。

> 纯本机运行：验证码只保存在本机加密存储里；不联网、不收集数据、无广告、无内购。

![Vault](design/exports/02_Vault.png)

支持语言：中文（简体）/ English（跟随系统语言）。

## 功能

- **TOTP 引擎**：Base32 密钥、HOTP 动态截断、SHA1 / SHA256 / SHA512、6 / 8 位、周期 15–120 秒（默认 30）
- **门控**：每次进入需系统身份认证；人脸（ATL4）、指纹、PIN 保底；后台/锁屏自动回锁；宽限期可选 15/30/60 秒
- **本机加密存储**：条目/设置经 AES-256-GCM 加密；`local_dek` 由 HUKS 设备密钥包裹；删除/清空需确认
- **显示与复制**：列表默认隐藏验证码，「＋」菜单开关「显示一次性密码」（不持久化）；详情页大验证码 + 显眼倒计时环；点击复制，30 秒后自动清空剪贴板
- **迁移**：生成 Google 兼容 `otpauth-migration://` 二维码（每码 ≤10 条、分批）；扫描二维码 / 从相册识别添加；单条 `otpauth://` 解析
- **系统云备份（华为云空间）**：可把 L2 加密容器写入应用云备份目录，由系统云备份随设备数据上传；换机/重装后读回并用隐私口令解锁恢复（需系统云备份包含本应用）
- **隐私口令（L2）**：≥10 位口令 + 弱口令检测、PBKDF2-SHA256 派生、恢复码、失败退避；L2 加密容器在云端不可解密
- **安全能力**：窗口隐私模式（禁止截屏/录屏）；系统级防窥保护（按应用授权，由系统施加）；超级隐私模式提示
- **界面**：按设计稿实现 12+ 页面（Gate / 验证码列表 / 详情 / 条目设置 / 手动添加 / 设置 / L2 / 备份与恢复 / 转移二维码 / 关于与隐私政策等）

| 门控 | 详情 |
|---|---|
| ![Gate](design/exports/01_Gate.png) | ![Detail](design/exports/04_Detail.png) |

## 目录结构

```
app/            HarmonyOS ArkTS Stage 工程（entry 模块）
  entry/src/main/ets/
    core/         纯 TS 逻辑：totp / migration / backup / password / 平台密码绑定
    service/      密钥管理(HUKS)、加密存储、L2 口令、系统云备份容器、系统安全能力
    pages/        Index.ets（单页多视图）
    entryability/ EntryAbility.ets（生命周期、崩溃日志、后台锁定信号）
    entrybackupability/ EntryBackupAbility.ets（系统云备份扩展）
design/         UI 设计稿（42 帧画板导出 PNG）与 FigCraft 脚本
tools/          Node 测试（154 项：TOTP 47 / Migration 80 / Backup 17 / Password 10）
.artifacts/     规范：UI 设计、备份协议、迁移格式、验收判据
.investigations/ 设计审查与实现审查记录
```

## 构建

需要华为 HarmonyOS Command Line Tools（含 API 20+ SDK 与 hvigorw）。

```bash
cd app
ohpm install --all
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
# 产物：app/entry/build/default/outputs/default/entry-default-unsigned.hap
```

签名：用 `hap-sign-tool sign-app`（AGC 申请的调试/发布证书与 Profile），例如：

```bash
java -jar $CLT/sdk/default/openharmony/toolchains/lib/hap-sign-tool.jar sign-app \
  -mode localSign -keyAlias <alias> -keyPwd <pwd> \
  -appCertFile <cert.cer> -profileFile <profile.p7b> \
  -inFile entry-default-unsigned.hap -outFile entry-default-signed.hap \
  -signAlg SHA256withECDSA -keystoreFile <key.p12> -keystorePwd <pwd> \
  -compatibleVersion 20 -signCode 1
hdc install -r entry-default-signed.hap
```

## 测试

```bash
bash tools/run-core-tests.sh   # 需要 Node.js；输出 154 passed, 0 failed
```

## 权限说明

| 权限 | 用途 |
|---|---|
| `ohos.permission.ACCESS_BIOMETRIC` | 门控的系统身份认证（人脸/指纹/PIN） |
| `ohos.permission.PRIVACY_WINDOW` | 窗口隐私模式，禁止截屏/录屏 |
| `ohos.permission.INTERNET` / `GET_NETWORK_INFO` | 系统能力声明（应用不直接联网上传任何数据） |

## 已知限制

- 系统云备份是否包含本应用由华为侧云备份配置决定（实测某机型备份名单未含本应用，`isSupportAppDataBackup=false`）；应用内「写入系统云备份 / 从系统云备份恢复」功能已完成并验证，待上架/华为侧纳入后可与系统云空间联动。
- 防窥保护为系统级能力（系统开关 + 按应用授权），由系统施加隐藏；App 不申请受限权限 `DLP_GET_HIDE_STATUS`（普通签名无法安装）。
- 相机扫码、相册识别、与 Google Authenticator 互扫迁移的真机联调尚未完成。
- 本地存储目前是 Preferences 加密 JSON（非 RelationalStore）；`aa_vault_key` 未做 HUKS 用户认证访问控制（应用层门控：认证成功前不加载数据，锁定时清内存）。

## 许可

[MIT Non-Commercial License (MIT-NC)](LICENSE)

个人、教育、研究等非商业用途免费；**商业用途（含付费、内购、广告变现等）需事先获得版权持有人书面许可**。本许可不是 OSI 认可的开源许可。
