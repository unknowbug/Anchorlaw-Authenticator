# AA验证器 — 应用市场上架素材

## 基本信息

- 应用名称：AA验证器
- 包名：com.anchorlaw.authenticator
- 版本：1.0.0 (versionCode 1000000)
- 类别：工具 > 效率（或 实用工具）
- 简介（一句话）：开源 · 全免费 · 无广告的 HarmonyOS TOTP 双因素验证器

## 简短描述（建议 30 字内）

开源、全免费、无广告的验证器；验证码加密只存本机。

## 详细描述

AA验证器是一个开源、全免费、无广告的 TOTP 双因素验证器。

• 纯本机运行：验证码密钥经 AES-256-GCM 加密保存，密钥由设备 HUKS 保护；不联网、不收集任何数据、无第三方 SDK、无广告、无内购。
• 系统门控：每次进入需人脸/指纹/PIN 认证；退到后台自动锁定。
• 支持标准 TOTP：SHA1/SHA256/SHA512、6/8 位、周期 15–120 秒（默认 30）。
• 迁移方便：兼容 Google Authenticator 迁移二维码（导出/扫码导入），也支持手动输入与从相册识别二维码。
• 系统云备份：可用隐私口令把加密备份写入应用数据，由华为云空间随系统数据备份（是否包含本应用由系统云备份配置决定）。
• 隐私保护：禁止截屏/录屏、防窥保护（系统级）、复制验证码 30 秒后自动清空剪贴板。
• 完全开源（MIT-NC 非商业许可），欢迎审查代码。

## 更新说明（1.0.0）

首个版本。

## 隐私政策

https://github.com/unknowbug/Anchorlaw-Authenticator/blob/master/PRIVACY.md

## 截屏（store/screenshots，1080×2400）

01_Gate.png、02_Vault.png、04_Detail.png、07_ManualAdd.png、08_Settings.png、16_Transfer_QR.png

## 图标

store/icon-1024.png

## 待办（需在 AGC 完成）

- 应用包名已建（App ID 6917624900572650648）
- 创建**发布证书**（上传 `~/Downloads/aa-release.csr`）→ 下载 `.cer`
- 创建**发布 Profile**（类型：发布；选应用 + 发布证书）→ 下载 `.p7b`
- 用发布证书/Profile 签 release HAP 并上传 AGC 审核
- 中国大陆上架需要：APP 备案（工信部）、实名认证开发者账号、隐私政策 URL、应用分类与分级、截图/图标
