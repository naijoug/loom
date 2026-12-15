# Codewhale（原 DeepSeek-TUI）

[codewhale-hq/Codewhale](https://github.com/codewhale-hq/Codewhale) @ [`2e69fed`](https://github.com/codewhale-hq/Codewhale/tree/2e69fed89fe93acb1f874a89d65b011cc34461d0)（2026-12-10）· 41.2k ★ · Rust · MIT

> **初查记录（2026-12-10）**　原 Hmbown/DeepSeek-TUI，GitHub 已重定向；README 说明它从 `deepseek-tui` 起步并保持向后兼容。读取 README 与 `docs/` 列表。本调研中「DeepSeek 系列」指它。

## 定位

Rust 终端编码 Agent，默认模型是 DeepSeek（`deepseek-flash`），也支持 50 多个 provider 和本地模型。强调多 Agent「舰队」、OS 沙箱和可核对的「回执」。[README.md](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/README.md)

## 功能全景与技术架构

**终端与无界面入口 → 运行时与任务管理 → 工具权限和执行 → 会话记录**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 选择载体 | TUI 适合持续互动，exec 适合无需人值守的调用，ACP 让编辑器托管交互。Runtime API 为独立客户端提供另一条路线。不同入口共享任务概念。 | [ARCHITECTURE](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/docs/ARCHITECTURE.md) · [AGENT_RUNTIME](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/docs/AGENT_RUNTIME.md) · [ACP](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/docs/ACP.md) |
| 执行许可 | 请求经过工具定义、授权顺序与执行边界。自动审核、用户批准和底层沙箱各自决定不同问题。执行结果要保留本次工具的上下文与许可依据。 | [AUTHORIZATION_ORDER](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/docs/AUTHORIZATION_ORDER.md) |
| 任务编排 | 小任务直接调用工具，协同任务用 fleet，复杂依赖可写 Python 工作流。Monty 在受限环境解释编排代码，实际系统操作交给任务执行者。 | [AUTOMATIC_WORKFLOWS](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/docs/AUTOMATIC_WORKFLOWS.md) |
| 长任务 | 任务循环维护步骤预算、待回应输入和压缩状态。旧信息可摘要，未闭合调用和后台任务引用必须保留。失败的压缩不能替换最后一份可用历史。 | [AGENT_RUNTIME](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/docs/AGENT_RUNTIME.md) · [ARCHITECTURE](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/docs/ARCHITECTURE.md) |
| 远程运行 | Cloud dispatch 属于预览，需要对应账号和服务。桌面与终端通过相同对话 ID 打开远端任务，关闭其中一个查看器不终止计算。 | [CLOUD_DISPATCH](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/docs/CLOUD_DISPATCH.md) |

### 运行路径与状态归属

Rust workspace 逐步拆出引擎、网络、通知和 app-server。架构说明仍将 TUI 列为多条实际执行路径的承载者。接入时要沿具体命令追到回合、审批和工具执行模块，不能只根据 crate 名称推断边界。

**源码入口**　[回合预算](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/crates/engine/src/core/turn.rs) · [压缩策略](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/crates/engine/src/compaction.rs) · [审批响应](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/crates/engine/src/core/engine/approval.rs) · [ACP服务](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/crates/app-server/src/acp_server.rs) · [执行上下文](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/crates/engine/src/tools/execution_envelope.rs)

## 压缩后哪些信息必须还在

同一长任务跨过压缩阈值时，当前要求、未结束的工具调用和后台工作引用都影响下一步。产品把保护范围写成带版本的字段规则，区分可摘要内容与必须保留的事实。

文档给近期对话分配扣除固定前缀后阈值的五分之一，上限为估算 20000 token。完整调用与结果配对优先，允许单次交换超出预算。历史改写前先存档，失败不能用占位摘要替换有效历史。

**Loom 验收建议**　构造跨阈值的多工具批次，压缩后核对调用 ID、尚未结束的任务及工作目录。切换分支后应重新读取当前状态。

文档与实现　[SURVIVAL_CONTRACT.md L5](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/crates/engine/src/compaction/SURVIVAL_CONTRACT.md#L5) · [survival_contract.rs L11](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/crates/engine/src/compaction/survival_contract.rs#L11) · [compaction_archive.rs](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/crates/engine/src/compaction_archive.rs)

[检索该产品的文档](../sources.html#h12) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | Rust；安装脚本（校验和）、winget、cargo、Scoop、Nix、Termux |
| HU2 核心架构 | 一个 Rust 引擎，所有入口共用 |
| HU3 模型层 | 50+ provider；`/model auto` 按回合路由；Ollama、vLLM、SGLang |
| HU4 工具执行与隔离 | **OS 沙箱**：macOS Seatbelt、Linux bubblewrap（Windows 暂无）；沙箱内命令读不到 `~/.ssh`、`~/.aws`、`.env` |
| HU5 会话存储 | SQLite 保存线程元数据与历史恢复资料，活动记录由 Engine 与 SessionManager 写入。审批另有 approval_receipts.jsonl。[所有权](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/crates/state/src/lib.rs#L1) · [审批记录](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/docs/ARCHITECTURE.md#L476) |
| HU6 前端形态 | TUI、本机 Web（`codewhale web`，127.0.0.1）、社区 VS Code 扩展 |
| HU7 对外接入 | `codewhale exec`（headless）；**`codewhale app-server --http`**：本机 HTTP Runtime API，提供线程、事件、审批和每回合 diff；`codewhale serve --acp` |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1–HB3 | 文件、Shell、检索 | ✓ | — |
| HB4 | 权限与审批档位 | ✓ | 五档，见下 |
| HB5 | 会话续接与历史 | ✓ | — |
| HB6 | 上下文压缩 | ？ | — |
| HB7 | 多模型 | ✓ | 会话中可换 |
| HB8 | 项目指令文件 | ？ | — |
| HB9 | 非交互模式 | ✓ | `exec`，`--auto` 为 Full Access |
| HB10 | MCP 客户端 | ✓ | — |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HB4、HA02、HA23 | **五档权限** | Ask → Accept Edits（默认，仓库内编辑自动应用，命令要问）→ Plan（只读）→ Auto-Review（规则 + 审核模型）→ Full Access（关闭 OS 沙箱）。审批时 `y` 一次、`a` 本会话同类放行、`n` 拒绝 | 可借鉴：「只自动接受编辑」档与「本会话同类放行」 |
| — | **回执** | `/receipts` 记录改动文件、命令、网页与 MCP 调用、子 Agent、审批、失败；退出后可 `codewhale receipts --last`。[RECEIPTS.md](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/docs/RECEIPTS.md) | 可借鉴：回合摘要 |
| HA11 | 撤销与恢复 | `/undo` 撤销上一回合及文件改动；`/restore` 回到更早快照 | 可借鉴 |
| HA13 | 目标 | `/goal` 跨回合目标 | — |
| HA01、HA31 | 子 Agent、Fleet、workflow | 按角色和模型组织的 Fleet；仓库内检查的 workflow | — |
| HA16、HA17、HA20 | Hooks、技能、插件 | 插件市场；兼容 Claude Code 插件 | — |
| HA09 | Code mode | 实验性 `execute_tools`，在原审批规则下批量调用 | — |
| HA34、HA37 | PR 评审 | `codewhale review --pr N`；可部署成自己的 GitHub bot | — |
| HA38 | 成本 | `/cost` 与底栏；`/turn inspect` 看延迟和花费；价格未知显示「未知」而不是「免费」 | 可借鉴 |
| — | 请求预览 | `/preview-request` 发送前查看脱敏后的请求 | 可借鉴 |
| HA14、HA06、HA44 | 记忆、LSP、语音 | 各有文档 | — |
| HA39 | 遥测 | 默认开启聚合遥测，可关闭 | — |

## 值得参考的实现

- **Runtime API 带每回合 diff**：宿主不用自己算改动。[RUNTIME_API.md](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/docs/RUNTIME_API.md)
- **沙箱默认挡凭据路径**：即使命令被批准，也读不到常见密钥文件。
- **未知价格不显示为 0**。

## 不宜照搬

- 默认开启遥测。
