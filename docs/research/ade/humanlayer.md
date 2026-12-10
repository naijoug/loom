# HumanLayer（CodeLayer / Riptide）

[humanlayer/humanlayer](https://github.com/humanlayer/humanlayer) @ [`08f6748`](https://github.com/humanlayer/humanlayer/tree/08f6748f390ce95281da36eb2e568ae04f55b09f)（2026-12-06）· 13.0k ★ · TypeScript（Bun、Electron / Tauri、Hono、Electric SQL）· Apache-2.0

## 定位

面向团队的「任务 + 工作流」型 ADE：一个任务包含多个会话（调研、设计、实现、评审），共享任务产物（研究文档、设计文档、实施计划），可以评论、跨机器继续。会话由桌面 App 启动的本机 daemon 或远程 daemon 执行，状态经云端 API 同步到桌面、网页和手机。2026-11 起核心开源，托管云服务因并入 Factory 停止接收新组织。[release-notes.md#L5-L12](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/release-notes.md#L5-L12)

## 架构

- **组件**：`apps/riptide-ui`（Web 与桌面共用界面）、`riptide-electron` / `riptide-native`（macOS 外壳）、`riptide-daemon`（在主机上运行会话）、`cli`（`humanlayer` 命令，也携带 daemon）、`riptide-api`（oRPC + Hono）、Electric 把 Postgres 同步到客户端。[README.md#L7-L23](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/README.md#L7-L23)
- **Agent**：Claude Code 通过 Agent SDK 运行并挂载 HumanLayer 自己的 MCP 与 hooks；Codex 走自建的 `execute-codelayer`。[agents/](https://github.com/humanlayer/humanlayer/tree/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-daemon/src/agents)
- **工作区配置**：仓库内 `.humanlayer/workspace.json`（团队共享）+ `.humanlayer/workspace.local.json`（本机覆盖），合并为有效配置；可声明多个仓库，各建一个 worktree，指定主仓库、`sourceRef`、要复制的本地文件和 setup 命令。[workspace-model.md](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/explanation/workspace-model.md)
- **远程 daemon**：API 分发工作，daemon 回传事件；主机休眠时等待输入的会话可继续，daemon 约两分钟无响应则把运行中或等待审批的会话标为失败。[remote-daemons.md](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/explanation/remote-daemons.md)

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 任务 > 会话两层模型 | 一个任务下多个阶段会话，共享产物与评论 | 可借鉴：Loom 项目下的对话可按任务分组 |
| RPI 工作流 | 问题 → 调研 → 设计讨论 → 结构大纲 → 实现 → PR；另有 PRD/TDD、Oneshot、Freeform | 可借鉴：与 Loom 调研模式衔接 |
| 工作流 skills | `/rpi:create-research` 等成对的 create / iterate 命令 | 可借鉴（作为提示模板） |
| 任务产物同步 | 研究、设计、计划文档存为任务文件，可在线评论 | 可借鉴 |
| 多仓库 worktree | 一次为多个兄弟仓库建 worktree | 可借鉴（低优先级） |
| 共享 + 本机配置合并 | workspace.json / workspace.local.json | 可借鉴：Loom 项目设置可沿用此分层 |
| setup 命令与文件复制 | 新 worktree 自动运行 `bun install`，复制 `.env` 等 | 可借鉴 |
| Diff 评审与行内评论 | 变更文件树，全屏 diff，评论回送给 Agent | 可借鉴 |
| 审批白名单 | 产物目录读写、特定命令前缀、评论 MCP 工具自动放行 | 可借鉴：配合「自动审核」 |
| 远程 daemon 与无头运行 | Linux / Windows / 私网主机；只用远程主机 | 不适用（当前范围是本机） |
| 自动化会话 | `humanlayer automation run` 在 CI 中运行一个会话 | 可借鉴：`loom run` 已有同类能力 |
| 集成 | GitHub issue、Linear、Jira、Slack 通知 | 不适用（当前） |
| 多人同时输入 | 多个成员在同一个会话中提示 | 不适用 |
| 用量统计 | 统计 token 使用 | 可借鉴 |

## 值得参考的实现

- **审批白名单**规则清晰，只放行低风险、可逆的操作：[whitelist.ts#L65-L95](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-daemon/src/agents/claudecode/whitelist.ts#L65-L95)
- **工作流阶段说明**：先确认事实再做设计，每个阶段产出可评审的短文档。[workflow-phases.md](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/explanation/workflow-phases.md)
- **daemon 生命周期边界**：关闭本机 daemon 时只停自己启动的进程，不自动恢复被中断的工作。

## 不宜照搬

- 依赖云端 API 与 Postgres 同步；Loom 坚持本机优先。
- 范围过大（计费、组织、多 Lambda），只取任务模型、工作流和评审设计。
