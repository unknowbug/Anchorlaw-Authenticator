# 锚点验证器 — 应用市场上架素材

## 基本信息

- 应用名称：锚点验证器
- 包名：com.anchorlaw.authenticator
- 版本：1.0.1 (versionCode 1000001)
- 类别：工具 > 效率（或 实用工具）
- 简介（一句话）：开源 · 全免费 · 无广告的 HarmonyOS TOTP 双因素验证器

## 简短描述（建议 30 字内）

开源、全免费、无广告的验证器；验证码加密只存本机。

## 详细描述

锚点验证器是一个开源、全免费、无广告的 TOTP 双因素验证器。

• 纯本机运行：验证码密钥经 AES-256-GCM 加密保存，密钥由设备 HUKS 保护；不联网、不收集任何数据、无第三方 SDK、无广告、无内购。
• 系统门控：每次进入需人脸/指纹/PIN 认证；退到后台自动锁定。
• 支持标准 TOTP：SHA1/SHA256/SHA512、6/8 位、周期 15–120 秒（默认 30）。
• 迁移方便：标准 otpauth 二维码迁移（导出/扫码导入，每码 10 条自动分批），也支持手动输入与从相册识别二维码。
• 系统云备份：可用隐私口令把加密备份写入应用数据，由华为云空间随系统数据备份（是否包含本应用由系统云备份配置决定）。
• 隐私保护：禁止截屏/录屏、防窥保护（系统级）、复制验证码 30 秒后自动清空剪贴板。
• 完全开源（MIT-NC 非商业许可），欢迎审查代码。

## 更新说明（1.0.1）

首个版本：开源、全免费、无广告的鸿蒙 TOTP 验证器。

## 隐私政策

https://github.com/unknowbug/Anchorlaw-Authenticator/blob/master/PRIVACY.md

## 截屏

**16:9（1920×1080，上架首选）— `store/screenshots-16x9/`**，中英各 6 张：

| 页面 | 中文 | English |
|---|---|---|
| 身份门控 | `01_Gate_zh.png` | `01_Gate_en.png` |
| 验证码列表 | `02_Vault_zh.png` | `02_Vault_en.png` |
| 详情 / 倒计时环 | `04_Detail_zh.png` | `04_Detail_en.png` |
| 手动添加 | `07_ManualAdd_zh.png` | `07_ManualAdd_en.png` |
| 隐私口令 L2 | `09_L2_Setup_zh.png` | `09_L2_Setup_en.png` |
| 二维码迁移 | `16_Transfer_QR_zh.png` | `16_Transfer_QR_en.png` |

生成脚本：`design/build_store_16x9.py`（源图 360×800 样机图，非真机截图）。中文版样机取自 `design/exports/*.png`（设计画板）；英文版样机由 `design/build_mock_en.py` 按同一布局用 Pillow 重绘为英文界面（输出 `design/exports-en/*.png`）——应用名、按钮、说明全部为英文（含门控页显示 `Anchorlaw Authenticator`）。

> 截图里的迁移二维码是**装饰性伪码**（设计画板 `qr_pseudo()` 随机点阵，无任何编码内容，扫描无结果），属有意为之；真实迁移二维码只在 App 运行时的「转移账户」页内生成。

**竖版（1080×2400）— `store/screenshots/`**：`01_Gate.png`、`02_Vault.png`、`04_Detail.png`、`07_ManualAdd.png`、`09_L2_Setup.png`、`16_Transfer_QR.png`

## 图标

store/icon-1024.png

## 待办（需在 AGC 完成）

- 应用包名已建（App ID 6917624900572650648）
- 发布证书 `锚点验证器.cer` + 发布 Profile `锚点验证器发布Release.p7b` 已就绪
- 发布签名包（**AGC 上传用 .app**）：`~/Downloads/锚点验证器-1.0.1-release-signed.app`（内部 entry-default.hap 与 .app 容器均已用发布证书/Profile 签名，两级 verify-app 通过；由 `tools/build-release-app.sh` 生成）
- 安装/云测试用签名 HAP：`~/Downloads/锚点验证器-1.0.1-release-signed.hap`（332,405 字节）
- 在 AGC「应用上架」上传软件包并提交审核
- 中国大陆上架需要：APP 备案（工信部）、实名认证开发者账号、隐私政策 URL、应用分类与分级、截图/图标
