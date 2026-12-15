# Agent Orchestrator（Orchestrator.inc）

[OrchestratorInc/agent-orchestrator](https://github.com/OrchestratorInc/agent-orchestrator) @ [`b7b9481`](https://github.com/OrchestratorInc/agent-orchestrator/tree/b7b948156ae3f374fba6c6b3603c24902f06e505)（2026-12-10）· 15.7k ★ · Go daemon + Electron/React 桌面 + Flutter 移动端 · Apache-2.0

> **初查记录（2026-12-10）**　按固定提交通过 GitHub API 读取文件树和 `docs/`。

## 定位

管理一组并行 Agent 的本机桌面工作台：项目主 Agent 规划工作，为每一块启动一个 worker（独立 worktree），只在需要人时回来；CI 失败、评审意见、合并冲突自动回送给负责该分支的 worker，直到 PR 获批。可选评审 Agent 先读每个 PR。

## 功能全景与技术架构

**项目 → 编排会话与 worker → 运行主机 → PR 生命周期**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 配置项目 | 设置仓库、Agent、工作区和终端运行方式。编排会话负责拆分分配，worker 各自实现，面板集中呈现工作中、待输入、待评审等状态。 | [agent-setup](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/frontend/src/docs/content/agent-setup.mdx) · [lifecycle-automation](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/frontend/src/docs/content/configuration/lifecycle-automation.mdx) |
| 接续现有工作 | 能导入已有 Claude Code 或 Codex 会话。结构化 Chat 便于观察事件，TUI 保留原命令行。是否可以切换、分叉和接续取决于适配器及可用历史。 | [import-sessions](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/frontend/src/docs/content/guides/import-sessions.mdx) |
| 交付控制 | 通过认领建立 PR 与 worker 的关系。自动处理检查失败和自动回复评审分开设置，单纯替别人做 review 时可关闭接管，避免把反馈发回错误的任务。 | [reactions](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/frontend/src/docs/content/guides/reactions.mdx) |
| 人工接管 | 生命周期规则将新失败、未处理意见和冲突回送原会话。把已交付的反馈记下来，轮询遇到相同事件避免重复发起。定时触发另属 Automations。 | [lifecycle-automation](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/frontend/src/docs/content/configuration/lifecycle-automation.mdx) · [reactions](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/frontend/src/docs/content/guides/reactions.mdx) |
| 本机与云端 | Connect Mobile 连接自己的主机，Cloud 在远端工作区运行。Cloud 要有相应构建、账号权限、仓库授权和单独的 Agent 连接。本机登录不能证明云端可用。 | [cloud](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/frontend/src/docs/content/guides/cloud.mdx) |

### 运行路径与状态归属

Go daemon 管项目和生命周期，独立 Chat host 承载结构化会话，tmux 适配终端，MCP 目录对外提供操作。PR 归属与去重状态在执行器之外维护，所以界面重开后仍可判断反馈归谁处理。

**源码入口**　[运行生命周期](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/backend/internal/lifecycle/manager.go) · [常驻进程](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/backend/internal/daemon/daemon.go) · [聊天宿主](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/backend/cmd/ao-chat-host/main.go) · [PR认领](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/backend/internal/service/session/claim_pr.go) · [终端适配](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/backend/internal/adapters/runtime/tmux/tmux.go) · [MCP目录](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/backend/internal/mcpserver/catalog.go) · [反馈路由](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/backend/internal/lifecycle/reactions.go)

## 让 PR 反馈回到原任务

会话认领 PR 后，失败检查、待处理评审和符合条件的冲突可回到负责的工作会话。自动修 CI 和自动处理评审有独立开关。以审阅者身份认领时可关闭自动修复，重新开启不会补发停用期间的评论。

文档将这些行为定义为内置规则。生命周期模块记录已投递事件的去重签名，部分投递成功后下一次轮询只需重试剩余部分。定时执行则属于另一类自动化。

**Loom 验收建议**　把“谁负责这个 PR”作为会话关系保存。模拟同一检查被反复轮询、部分评论投递失败以及审阅者接手，确保不会重复启动修复。

文档与实现　[reactions.mdx L11](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/frontend/src/docs/content/guides/reactions.mdx#L11) · [reactions.go L209](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/backend/internal/lifecycle/reactions.go#L209)

[检索该产品的文档](../sources.html#a11) · [官方入口](https://docs.orchestrator.inc) · [官网原始索引](https://docs.orchestrator.inc/llms.txt) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Electron + React；Flutter 手机端 |
| U2 后台 | Go daemon；每个 Chat 会话一个独立的 provider host |
| U3 与本机 Agent 的通信 | TUI 模式：PTY 中运行原生 CLI；Chat 模式：Codex app-server、ACP（Claude 也经 ACP） |
| U4 / U5 状态与审批 | TUI 用 hooks，Chat 用协议事件 |
| U6 客户端与后台 | 本机 HTTP；provider host 用回环 TCP + 能力令牌 |
| U7 存储 | SQLite |

### 实现细节

[docs/architecture.md](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/docs/architecture.md)

- **长期运行的 Go daemon**：`backend/internal/` 下有 adapters（各 Agent）、session_manager、lifecycle、observe、storage（SQLite 迁移）、httpd、mcpserver、mobilebridge。
- **两种界面模式**：TUI 会话在原生 PTY / ConPTY 中运行 Agent（tmux 为旧的兜底方案）；Chat 会话运行原生协议控制器，没有终端。两种模式可以通过持久化的交接切换同一会话，但不会同时在线。
- **观察 → 更新 → 推导**：只持久化事实（`activity_state`：active / idle / waiting_input / blocked / exited，`hibernated_at`，`is_terminated`，会话模式与代际，PR / 检查 / 评论表）；`working`、`needs_input`、`ci_failed`、`mergeable` 等显示状态在读取时计算，从不存储。
- **独立的 provider host**（ADR 0003）：Codex app-server 和 ACP 进程不再是 daemon 的子进程，而是每个会话一个分离的 `ao chat-host`。它只监听临时回环端口，256 位能力令牌和协议版本写在权限 0600 的描述文件里，同一时间只允许一个控制端连接。daemon 或桌面 App 重启、更新时，进行中的回合不会中断；新 daemon 重新连接时，host 保留了 JSON-RPC 关联、待处理交互和已确认提示的重放。[0003-persistent-chat-provider-host.md](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/docs/adr/0003-persistent-chat-provider-host.md)
- **Chat 休眠**：只在最近一回合已落定、空闲、没有打开的 Chat 视图、原生会话支持恢复时才停止 provider host；打开、发送或中继消息时在后台唤醒。

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ | **ACP 与多种 harness**：Claude、Codex、Gemini、Amp、Pi 等，另有 ACP 绑定 | 已有（多适配 + ACP） |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | — | — |
| B4 | 工具审批与权限档位 | ✓ | — | — |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | **无项目会话**：项目外的聊天 | 可借鉴 |
| B7 | 模型选择 | ✓ | **中途换 Agent / 模型 / 推理强度**：会话内切换 | 部分已有（模型选择） |
| B8 | 内置终端 | ✓ | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A24 | **事件与计划任务** | 由 [daemon 调度](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/backend/internal/service/automation/scheduler.go)重复或外部触发的会话 | A24：001、002、003、004、008、009、010、012、013、014、015、018 | 参考 |
| A04、A03 | **CI / 评审回送**（A04 CI 与评审意见回送 Agent；A03 提交、推送与 PR） | 失败检查、评审意见、冲突回送给对应 worker | A04：013；A03：001、005、008、012、013、016、017、018 | 可借鉴（低优先级） |
| A05 | **评审 Agent**（A05 AI 辅助评审） | PR 在人工之前先由 Agent 评审 | A05：002、009、013、017 | 可借鉴（低优先级） |
| A07 | **Claude 会话分叉**（A07 分叉、编辑早先消息） | Chat 模式的 Claude ACP 驱动支持分叉，[fork_session.go](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/backend/internal/adapters/chatdriver/claudeacp/fork_session.go) | A07：001、005、006、007、008、012、018 | 可借鉴 |
| A16 | **会话看板**（A16 全局状态总览） | 按 Agent 状态、PR、CI、评审自动分道，需要人的排在最前 | A16：002、004、012、013、018、019 | 可借鉴 |
| A20 | **重启不中断回合**（A20 后台升级或重启不中断） | provider host 独立于 daemon，见「底层与通信」 | A20：008、018 | 可借鉴：loomd 重启会中断回合 |
| A21 | **Chat 休眠**（A21 Agent 休眠与恢复） | 满足条件时停止空闲会话的 provider host，打开、发送时唤醒 | A21：004 | 部分已有（空闲 5 分钟回收进程） |
| A22 | **TUI ↔ Chat 切换**（A22 终端界面与结构化聊天切换） | 同一会话在终端 UI 和结构化聊天之间交接 | A22：006、008 | 可借鉴：Loom 终端页与 Chat 的关系 |
| A25、A01 | **编排 Agent**（A25 多 Agent 编排、团队、工作流；A01 Worktree 隔离） | 主 Agent 拆分任务、启动 worker、汇总 | A25：001、002、003、004、010、013、014、015；A01：001、005、008、010、012、013、014、016、017、018 | 不适用（当前） |
| A28 | **MCP 服务**（A28 把 App 能力开放给外部 Agent） | daemon 内置 `mcpserver`，供 Agent 调用 | A28：001、004、005、008、009 | 部分已有（`loom` CLI） |
| A33、A13 | **移动端**（A33 远程、Web、手机访问；A13 通知与注意力分级） | 推送提问与审批，回复、批准、打开终端、启动 worker | A33：001、003、004、005、006、007、008、010、012、013、014、015、017；A13：004、005、006、008、012、013、019 | 不适用（当前） |
| A36 | **每个 worker 一个浏览器**（A36 内置浏览器与预览） | 预览与测试应用 | A36：003、004、005、008、010、012、013、015、018 | 不适用于当前范围 |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 会话窗口 | 每个会话的聊天、额外终端、文件标签；右栏摘要与文件 | 部分已有 |
| 保持唤醒 | 有任务时阻止休眠（ADR 0006） | 可借鉴 |

## 值得参考的实现

- **provider host 与 daemon 分离**：loomd 目前直接持有 Agent 子进程，重启会中断回合。ADR 0003 给出了完整方案（能力令牌、单一控制端、重放）。
- **显示状态不落库，从事实推导**：避免状态不一致，适合 Loom 的运行状态和终端标签状态。
- **休眠条件表**：哪些状态绝不能停止进程写得很明确。
- **ADR 目录**：每个关键决策一份短文档，可供 Loom 的 `docs/plans/` 参照。

## 不宜照搬

- 回环 TCP + 令牌；Loom 可以用用户私有的 Unix socket 实现同样的分离。
- 自动化 hook 无认证（ADR 0007）和远程计算机操作（ADR 0008）超出 Loom 的安全边界。
