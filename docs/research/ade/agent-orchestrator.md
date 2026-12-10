# Agent Orchestrator（Orchestrator.inc）

[OrchestratorInc/agent-orchestrator](https://github.com/OrchestratorInc/agent-orchestrator) @ [`b7b9481`](https://github.com/OrchestratorInc/agent-orchestrator/tree/b7b948156ae3f374fba6c6b3603c24902f06e505)（2026-12-10）· 15.7k ★ · Go daemon + Electron/React 桌面 + Flutter 移动端 · Apache-2.0

> 按固定提交通过 GitHub API 读取文件树和 `docs/`。

## 定位

管理一组并行 Agent 的本机桌面工作台：项目主 Agent 规划工作，为每一块启动一个 worker（独立 worktree），只在需要人时回来；CI 失败、评审意见、合并冲突自动回送给负责该分支的 worker，直到 PR 获批。可选评审 Agent 先读每个 PR。

## 架构

[docs/architecture.md](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/docs/architecture.md)

- **长期运行的 Go daemon**：`backend/internal/` 下有 adapters（各 Agent）、session_manager、lifecycle、observe、storage（SQLite 迁移）、httpd、mcpserver、mobilebridge。
- **两种界面模式**：TUI 会话在原生 PTY / ConPTY 中运行 Agent（tmux 为旧的兜底方案）；Chat 会话运行原生协议控制器，没有终端。两种模式可以通过持久化的交接切换同一会话，但不会同时在线。
- **观察 → 更新 → 推导**：只持久化事实（`activity_state`：active / idle / waiting_input / blocked / exited，`hibernated_at`，`is_terminated`，会话模式与代际，PR / 检查 / 评论表）；`working`、`needs_input`、`ci_failed`、`mergeable` 等显示状态在读取时计算，从不存储。
- **独立的 provider host**（ADR 0003）：Codex app-server 和 ACP 进程不再是 daemon 的子进程，而是每个会话一个分离的 `ao chat-host`。它只监听临时回环端口，256 位能力令牌和协议版本写在权限 0600 的描述文件里，同一时间只允许一个控制端连接。daemon 或桌面 App 重启、更新时，进行中的回合不会中断；新 daemon 重新连接时，host 保留了 JSON-RPC 关联、待处理交互和已确认提示的重放。[0003-persistent-chat-provider-host.md](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/docs/adr/0003-persistent-chat-provider-host.md)
- **Chat 休眠**：只在最近一回合已落定、空闲、没有打开的 Chat 视图、原生会话支持恢复时才停止 provider host；打开、发送或中继消息时在后台唤醒。

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 编排 Agent | 主 Agent 拆分任务、启动 worker、汇总 | 不适用（当前） |
| 会话看板 | 按 Agent 状态、PR、CI、评审自动分道，需要人的排在最前 | 可借鉴 |
| CI / 评审回送 | 失败检查、评审意见、冲突回送给对应 worker | 可借鉴（低优先级） |
| 评审 Agent | PR 在人工之前先由 Agent 评审 | 可借鉴（低优先级） |
| TUI ↔ Chat 切换 | 同一会话在终端 UI 和结构化聊天之间交接 | 可借鉴：Loom 终端页与 Chat 的关系 |
| 中途换 Agent / 模型 / 推理强度 | 会话内切换 | 部分已有（模型选择） |
| 会话窗口 | 每个会话的聊天、额外终端、文件标签；右栏摘要与文件 | 部分已有 |
| 无项目会话 | 项目外的聊天 | 可借鉴 |
| 每个 worker 一个浏览器 | 预览与测试应用 | 不适用于当前范围 |
| 移动端 | 推送提问与审批，回复、批准、打开终端、启动 worker | 不适用（当前） |
| 保持唤醒 | 有任务时阻止休眠（ADR 0006） | 可借鉴 |
| ACP 与多种 harness | Claude、Codex、Gemini、Amp、Pi 等，另有 ACP 绑定 | 已有（多适配 + ACP） |

## 值得参考的实现

- **provider host 与 daemon 分离**：loomd 目前直接持有 Agent 子进程，重启会中断回合。ADR 0003 给出了完整方案（能力令牌、单一控制端、重放）。
- **显示状态不落库，从事实推导**：避免状态不一致，适合 Loom 的运行状态和终端标签状态。
- **休眠条件表**：哪些状态绝不能停止进程写得很明确。
- **ADR 目录**：每个关键决策一份短文档，可供 Loom 的 `docs/plans/` 参照。

## 不宜照搬

- 回环 TCP + 令牌；Loom 可以用用户私有的 Unix socket 实现同样的分离。
- 自动化 hook 无认证（ADR 0007）和远程计算机操作（ADR 0008）超出 Loom 的安全边界。
