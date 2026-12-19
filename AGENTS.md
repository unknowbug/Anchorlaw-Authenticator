# AGENTS.md — Anchorlaw-Authenticator 项目级索引

> 只索引不复制规则正文。协议正文：`spec/protocol-v1.0.md`（Anchorlaw v1.0，副本来自 `/home/Black/work/Anchorlaw/spec/`）。
> 本项目当前处于**设计阶段（技术文档）**：先做 UI 设计对齐，尚未进入实现。

## 会话开始（必做）

1. `.venv/bin/python -m anchorlaw report .` — 健康报告（scanner + 噪声卡 + 诊断）
2. `.venv/bin/python -m anchorlaw_scanner check .` — P1–P6 防御性模式扫描（当前阶段应无代码发现）
3. 读最近的 `.artifacts/index.yaml` 条目与 `.investigations/` 结论

## 工作区能力集合（本项目自带）

| 路径 | 作用 |
|---|---|
| `.venv/` | Python 3.12 虚拟环境（--system-site-packages）；`.pth` 指向 `/home/Black/work/Anchorlaw/python/anchorlaw` 与 `.../anchorlaw-scanner`，`anchorlaw_*` 工具在此工作区可直接用；`bin/anchorlaw`、`bin/anchorlaw-scanner` 为 CLI shim |
| `.anchorlaw/` | `anchorlaw init` 生成的协议状态目录（`noise_cards.json`） |
| `anchorlaw_stub.py` | Anchorlaw 装饰器桩（`@anchor.test` / `@anchor.idk`）；禁止手改，由 `anchorlaw init` 生成 |
| `.dsh/skills/anchor-*` | 11 个协议技能的项目级副本（anchor-challenge / concepts / degrade / judge / maintain / noise / scan / scout / test / worker / write）；宿主 `~/.dsh/skills` 有同一套 |
| `spec/protocol-v1.0.md` | 协议正文（只读参考） |
| `.artifacts/` | 正式产物与 `index.yaml` 主索引（Lead 单写） |
| `.investigations/` | 思维链、审查意见、命令原始输出 |

宿主级 `anchorlaw_*` 工具（scan / report / ai_context / status）已挂载；项目级技能由 DSH 自动发现 `.dsh/skills/`。

## 角色与流水线（Anchorlaw §15.4）

Judge 驱动四段流水线：**0 输入契约 → 1 实施规范 → 2 计划 → 3 并行实施 → 4 交付**。

- 判据先行：Judge 从已确认需求文档 + 技术约束规范推导验收判据（`.artifacts/`），实现向判据收敛。
- `confirmed` **只能由宿主人类授予**；AI 最高写 `candidate`，且 `candidate` 需带独立审查意见。
- 审查（Judge）只出意见不改 status：`.investigations/<task>/review-<NNN>.md`。
- 隔离：scout / worker / judge 在子代理（隔离子进程）中运行，只返回最终答案 + 产物引用。
- 同一判据 3 轮不收敛 → 硬停止，交人类（§9.4 retry cap）。
- 状态流转：`draft → candidate → confirmed`，单向。

## 当前阶段的任务约定

- 本阶段产出是**技术文档**（不是实现代码）：UI 设计规范、对齐清单、验收判据。
- 设计输入：`harmony-2fa-authenticator-design.md`（v0.1 草案，2026-12-19）。
- 设计约束（原文要点，不得在 UI 层弱化）：
  1. 每次进入 App 必须系统认证；**PIN 永远保底**；人脸只接受 **ATL4**，不达标就不出现人脸选项。
  2. 未认证不渲染任何 TOTP 数据（issuer/account/secret）。
  3. 备份分级：**L1** 华为账号 + 后端托管 DEK（无口令）；**L2** 可选，AES-256-GCM + 口令派生 KEK。
  4. TOTP：SHA1/SHA256/SHA512，位数 6/7/8，周期 30s 默认；离线 0 依赖网络。
  5. 不做 FIDO2/Passkey、通知式批准、密码管理器。

## 铁律（摘要）

- 声称必须有可验证实践锚：`@anchor.test`（description + test_fn + source，source ∈ trace/memory）；`@anchor.idk` 标边界（90 天 staleness）。
- 交付代码必须带全局崩溃捕获；不得吞异常。
- 重要结论带「猜测 → 验证 → 排除 → 发现」链条。
- 产物落盘并登记 `.artifacts/index.yaml`（Lead 写）；删除/移动已确认产物需人类确认。
- 版本：协议 `vX.Y` → `spec/protocol-vX.Y.md`；本项目文档版本 `v0.N`。

## 目录地图

```
AGENTS.md                          本文件
harmony-2fa-authenticator-design.md  设计输入（原始设计文档）
spec/protocol-v1.0.md              Anchorlaw 协议正文
.dsh/skills/                       11 个 anchor-* 项目技能
.artifacts/                        产物 + index.yaml
.investigations/                   思维链与审查意见
```
