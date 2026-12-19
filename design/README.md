# UI 设计稿 v0.24（FigCraft）

产品英文名：**Anchorlaw-Authenticator**（中文暂用「AA验证器」）。主界面沿用微软验证器的卡片列表骨架，配色为项目 token（鸿蒙蓝 #0A59F7）。

## 文件

| 路径 | 说明 |
|---|---|
| `figcraft/Anchorlaw-Authenticator-v0.24.figcraft` | 设计源文件（42 个画板，可在 FigCraft 桌面端打开继续编辑；副本在 ~/Documents/） |
| `scripts/screens.json` | FigCraft 命令脚本（由 `build_ui.py` 生成） |
| `build_ui.py` | 生成器：改布局/文案后重跑 |
| `exports/*.png` | 每个画板一张 360×800 渲染图 |
| `exports/00_Overview.png` | 全部画板横排总览 |

## 画板

| 画板 | 页面 |
|---|---|
| 01_Gate | 门控锁屏（系统认证入口） |
| 02_Vault | 验证码列表（默认：只显示账号信息，不显示码） |
| 03_Vault_Empty | 空态 |
| 04_Detail | 条目详情（点条目后才有大码 + 倒计时环；无算法/位数/周期、无高敏开关；右上「⋯」进条目设置，无删除按钮） |
| 05_PlusMenu | 右上「+」菜单：扫码 / 手动输入 / 相册 / **显示一次性密码（开关，默认关）** |
| 06_Vault_ShowCodes | 「显示一次性密码」打开：码 + 倒计时环在账号信息下一行，同一 Panel |
| 07_ManualAdd | 手动输入（位数只有 6 / 8） |
| 08_Settings | 设置（Tab 1） |
| 09_L2_Setup | 设置隐私口令（L2，带知晓勾选框） |
| 10_RecoveryCode | 恢复码（仅显示一次；允许截屏；无复制按钮） |
| 11_Backup_LoggedOut | 备份与恢复 · 未登录华为账号 |
| 12_Backup_LoggedIn | 备份与恢复 · 已登录无备份（手动「上传备份」；从不自动上传） |
| 13_Backup_Overwrite | 服务器上已存在备份 → 警告 + 「覆盖上传」确认（只允许一份实体） |
| 14_AutoRestore_Toast | 空库 + 已登录 → 自动下载云端备份（恢复提示） |
| 15_Transfer_Entry | 转移账户入口：生成转移二维码 / 扫描二维码导入 |
| 16_Transfer_QR | 转移二维码展示：禁截屏录屏（系统隐私模式）+ 防窥保护 chip、无倒计时、单屏一个码、无复制/保存 |
| 17_Transfer_Import | 扫码导入预览（3 个条目 → 确认导入） |
| 19_L2Status | 设置 → 隐私口令（L2）状态页 |
| 20_L2Confirm | 设置页启用 L2 的提醒窗（同口径） |
| 21_PassphraseSheet | 口令输入半模态 |
| 22_Vault_Dark | 主界面深色（默认隐藏码） |
| 23_Vault_Dark_ShowCodes | 主界面深色（显示码模式） |
| 24_DataConflict | 登录后本机有条目 + 云端有备份：数据对照提醒窗（不会自动合并/覆盖；保持本机 / 用云端覆盖） |
| 25_CloudRestoreConfirm | 从云端恢复覆盖本机的二次确认（列出将被替换的条目数与时间） |
| 26_AntiPeep_Mask | 鸿蒙防窥保护命中：检测到他人注视屏幕 → 隐藏二维码蒙层 |
| 27_SuperPrivacyNotice | 超级隐私模式开启：相机不可用 → 扫码不可用提示（手动输入仍可用） |
| 28_L2Enabled | L2 已启用状态页（修改口令 / 关闭 L2） |
| 29_L2DisableConfirm | 关闭 L2 确认（之后上传走 L1；现有 L2 云备份在下次覆盖前仍需口令；恢复码作废） |
| 30_RecoveryCodeEntry | 用恢复码解锁 |
| 32_About | 关于验证器 |
| 33_PrivacyPolicy | 隐私政策正文 |
| 34_ExportAuditLog | 导出留痕（只增不删，随系统云备份同步） |
| 36_L2ChangePassphrase | 修改隐私口令（当前口令 + 新口令 + 确认 + 知晓勾选） |

## 关键规则（本稿已画进图里）

- **列表默认隐藏码**；「+」菜单里「显示一次性密码」开关打开后列表才显示全部码；码与倒计时环在账号信息下一行，同一 Panel。
- **详情页**无高敏开关（高敏已取消），不显示算法/位数/周期；不可编辑（D43），右上「⋯」→ 条目设置 → 删除。
- **不查重**（D44）：添加重复条目允许存在，不弹确认，由用户自行删除。
- **删除条目（D41）**：详情页不显示删除按钮，右上「⋯」进 44_ItemMore 次级页 → 删除条目 → 41 确认框（仅二次确认，不做 PIN/生物验证）→ 直接删除。
- **本机操作（D42）**：清空本机数据——仅确认框（说明云端不受影响、不可撤销），不做 PIN/生物验证。
- **云端操作（D40）**：删除云端备份、用云端覆盖本机、覆盖上传云端备份——确认框后再过系统认证（PIN 或生物识别；人脸仍仅 ATL4）；取消/失败不执行。
- **手动排序（A9）**：Vault 顶栏排序图标 → 40_SortMode（拖动把手、长按拖动、右上「完成」），顺序写入 sort_order。
- **L2 口令规则（A10）**：强制至少 10 位 + 简单弱口令检测（如 1234567890、全同字符会被拒绝）。
- **V1 不做合并（A4）**：数据对照只有「保持本机 / 用云端覆盖」；设计文档 §10 合并规则删除。
- **L2 = 整库云端备份加密**（D39）：全库 L2 或全库 L1，二选一；不再有高敏/tier/单条加密。启用 L2 仍弹提醒窗（恢复备份时口令遗失无法恢复云端备份；恢复码可代替；均遗失则永久无法恢复）。本地看码不受 L2 影响。
- **云备份**：登录华为账号后可**手动**上传；从不自动上传；上传前检查云端，已有备份必须确认**覆盖**（仅一份实体）；仅当本机为空且已登录时自动下载恢复。
- **系统云备份**：只同步导出留痕（不含验证码与密钥）；BackupExtensionAbility 仅打包留痕目录。
- **导出留痕**：每次生成转移二维码记录一条，应用内不可删除，随系统云备份同步（34）。
- **本机有数据 + 云端有备份**：不自动下载/合并；登录后弹出数据对照提醒窗（本机 N 条 / 云端 M 条 + 备份时间）→ 保持本机（默认）或 用云端覆盖（二次确认，说明会删除本机 N 条）。备份页改为「数据情况」：本机条目 / 云端备份 / 上次备份。
- **迁移**：Google 兼容迁移二维码（otpauth-migration）+ 单条 otpauth://；V1 不做本地文件导出导入。
- **二维码展示页**：强制系统 PIN 认证后才生成；`setWindowPrivacyMode(true)`（需 `ohos.permission.PRIVACY_WINDOW`）成功后才渲染；**不设倒计时自动关闭**（与 Google/Microsoft 验证器一致），离开/切后台/锁屏立即失效；不落盘、不进剪贴板、不写日志。
- **防窥保护**：`@kit.DeviceSecurityKit` 的 `dlpAntiPeep`（系统以「长期人脸解锁者」判断机主；仅当机主在注视屏幕且同时有他人注视时返回 HIDE；需系统设置 > 隐私和安全 > 防窥保护 总开关 + 应用子开关；App 不能默认开启）。检测到窥视 → 立即蒙层隐藏敏感内容，文案「二维码已隐藏，请确认安全后再查看。」；不支持时不显示该 chip、正常展示。
- **恢复码页例外**：10_RecoveryCode 允许截屏（不启用窗口隐私模式），但为独立整页、只含恢复码与说明，不带任何账号/发行方/口令信息；防窥保护仍启用。
- **账号绑定（C7）**：本机 vault 记录最近绑定的华为账号 openid；换账号登录后，上传前必须二次确认「本机数据上次属于账号 A，上传到账号 B 会把 A 的条目备份到 B 的云端」，默认取消。退出登录≠删除云端备份。
- **不做设备能力兼容提示**（不在门控/界面嘲讽设备能力；Gate 页底部原「PIN 始终可用；人脸仅在设备支持支付级（ATL4）时提供」已删除）；Settings 页面底部中性提示建议开启防窥保护，并说明超级隐私模式开启后相机不可用、无法扫二维码添加（可手动输入 / 相册选择）。C16 保留「从相册选择」。
- **认证 UI 归属**：GatePage 是应用自己的「等待验证」页（图标 + 文案 + 验证身份按钮）；真正的人脸/指纹/PIN 认证界面由鸿蒙 UserAuthenticationKit 以系统弹窗呈现，应用不可自绘/改样式（WidgetParam 只能配 title 与 navigationButtonText）。
- **迁移二维码页面提示**：导入后请在新旧设备上核对同一账户的验证码是否一致；不一致则该条目迁移失败（不再单独弹不兼容窗）。
- **剪贴板**：复制 TOTP 码后 30 秒用系统剪贴板 `clearData/clearDataSync` 主动清空（先校验仍为本应用写入的内容）；不做自建存储。
- **显示一次性密码开关**：不持久化，锁定/重启复位为关；**L2 解锁会话**保持到锁屏/退后台；**免重复认证**默认关闭。
- **超级隐私模式**：订阅 `superPrivacyMode` 状态；开启时扫码相关页面显示「相机不可用」提示条（27_SuperPrivacyNotice）。
- **云端备份后端校验**：上传/下发时服务端校验 HUKS 密钥证明证书链 + challenge + 应用 ID。

安全审查：`.investigations/ui-design-alignment/security-review-001.md`

## 重新生成

```bash
python3 design/build_ui.py
flatpak run --filesystem=/home/Black/work --command=figcraft-cli ai.storyteller.figcraft \
  run design/scripts/screens.json --out design/figcraft/Anchorlaw-Authenticator-v0.24.figcraft
flatpak run --filesystem=/home/Black/work --command=figcraft-cli ai.storyteller.figcraft \
  export --node 02_Vault --out design/exports/02_Vault.png design/figcraft/Anchorlaw-Authenticator-v0.24.figcraft
```

## 设计 token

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

字体：中文 Noto Sans CJK SC；码与恢复码 Liberation Mono（等宽）。圆角：卡片 18、输入框/分段 12、按钮胶囊。
