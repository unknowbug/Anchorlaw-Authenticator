# UI 设计稿 v0.7（FigCraft）

锚点：主界面沿用微软验证器（Microsoft Authenticator）的卡片列表骨架，配色/圆角/字重按本项目 token（鸿蒙蓝 #0A59F7）调整。

## 文件

| 路径 | 说明 |
|---|---|
| `figcraft/Anchorlaw-Authenticator-v0.7.figcraft` | 设计源文件（17 个画板，可用 FigCraft 桌面端打开继续编辑） |
| `scripts/screens.json` | FigCraft 命令脚本（由 `build_ui.py` 生成） |
| `build_ui.py` | 生成器：改布局/文案后重跑即可 |
| `exports/*.png` | 每个画板一张 360×800 渲染图 |
| `exports/00_Overview.png` | 全部 17 个画板横排总览（4980×800） |

## 画板

| 画板 | 页面 |
|---|---|
| 01_Gate | 门控锁屏（系统认证入口） |
| 02_Vault | 验证码列表（主界面，**默认：只显示账号信息，不显示码**） |
| 03_Vault_Empty | 空态 |
| 04_Detail | 条目详情（点条目后才显示大码 + 倒计时环；不再显示算法/位数/周期，仅保留高敏开关） |
| 05_PlusMenu | 右上「+」弹出菜单：扫描二维码 / 手动输入密钥 / 从相册选择 / **显示一次性密码（开关，默认关）** |
| 06_Vault_ShowCodes | 「显示一次性密码」打开后的列表：码与倒计时环在账号信息的下一行，同一张 Panel 内 |
| 07_ManualAdd | 手动输入密钥（高级项展开） |
| 08_Settings | 设置（Tab 1） |
| 09_L2_Setup | 设置隐私口令（L2） |
| 10_RecoveryCode | 恢复码（仅显示一次） |
| 11_Backup | 备份与恢复（L1 / L2） |
| 12_Vault_Dark | 主界面深色（默认隐藏码） |
| 13_Vault_Dark_ShowCodes | 主界面深色（显示码模式） |
| 14_PassphraseSheet | 口令输入半模态（叠加在详情上） |
| 15_TierConfirm | 条目详情页：开启高敏（二级加密）时的提醒窗（恢复备份时隐私口令遗失则无法恢复该条 2FA 数据） |
| 16_L2Status | 设置 → 隐私口令（L2）状态页（未启用） |
| 17_L2Confirm | 设置页：点「启用隐私口令」后的同一口径提醒窗 → 继续进入 09_L2_Setup |

## 列表两种状态

- **默认（隐藏码）**：卡片高 76，左侧 44 头像 + 发行方/账号，右侧 chevron；点卡片进入详情看码。
- **显示一次性密码（开关打开）**：卡片高 116；第一行头像 + 发行方/账号（+ 高敏标签），第二行是码（28 等宽）与倒计时环（26），仍在同一张 Panel 内。
- 开关位置：右上「+」菜单最底部「显示一次性密码」。

## 重新生成

```bash
python3 design/build_ui.py
flatpak run --filesystem=/home/Black/work --command=figcraft-cli ai.storyteller.figcraft \
  run design/scripts/screens.json --out design/figcraft/Anchorlaw-Authenticator-v0.7.figcraft
flatpak run --filesystem=/home/Black/work --command=figcraft-cli ai.storyteller.figcraft \
  export --node 02_Vault --out design/exports/02_Vault.png design/figcraft/Anchorlaw-Authenticator-v0.7.figcraft
```

## 设计 token（本稿采用）

| token | 浅色 | 深色 |
|---|---|---|
| bg | #F1F3F5 | #000000 |
| surface | #FFFFFF | #1C1C1E |
| surface2 | #F5F6F7 | #2A2A2C |
| text1 | #182431 | #E6E8EB |
| text2 | #5E6670 | #A3A9B3 |
| text3 | #8A9099 | #7A8088 |
| brand | #0A59F7 | #317AF7 |
| brand_tint | #E7F0FF | #162741 |
| warning | #ED6F21 | #FF9F5A |
| danger | #E84026 | #FF6B5B |
| divider | #E5E7EA | #33353A |

排版：标题 28/700，卡片发行方 17/600，账号 13，码 28（列表）/54（详情）等宽数字，倒计时环 26（列表）/140（详情）。
圆角：卡片 18，输入框/分段 12，按钮胶囊。
