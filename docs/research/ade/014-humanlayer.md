# HumanLayer（CodeLayer / Riptide）

[humanlayer/humanlayer](https://github.com/humanlayer/humanlayer) @ [`08f6748`](https://github.com/humanlayer/humanlayer/tree/08f6748f390ce95281da36eb2e568ae04f55b09f)（2026-12-06）· 13.0k ★ · TypeScript（Bun、Electron / Tauri、Hono、Electric SQL）· Apache-2.0

## 定位

面向团队的「任务 + 工作流」型 ADE：一个任务包含多个会话（调研、设计、实现、评审），共享任务产物（研究文档、设计文档、实施计划），可以评论、跨机器继续。会话由桌面 App 启动的本机 daemon 或远程 daemon 执行，状态经云端 API 同步到桌面、网页和手机。2026-11 起核心开源，托管云服务因并入 Factory 停止接收新组织。[release-notes.md#L5-L12](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/release-notes.md#L5-L12)

## 功能全景与技术架构

**团队任务 → 阶段技能 → 工作站上的多个会话 → 产物、评论和审批**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 组织目标 | 一个任务容纳多轮会话、共享文件、审阅位置和历史。可以从 GitHub、Linear、Jira 的事项开始，研究、设计和实现不必放在一个无限增长的聊天中。 | [tasks](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/explanation/tasks.md) · [skills-workflows](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/guide/skills-workflows.md) |
| 选择流程 | 小修改走 Oneshot，需要调查和设计讨论时选 RPI。技能驱动阶段执行，用户在阶段间审阅成果，下一轮从任务文件接手。 | [skills-workflows](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/guide/skills-workflows.md) |
| 准备环境 | 工作空间定义所需仓库和准备方式，daemon 负责实际会话。仅使用远程工作站时可以关闭本机 daemon，桌面仍负责选择目标和协作。 | [local-daemon](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/guide/local-daemon.md) · [workspaces](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/guide/workspaces.md) |
| 团队反馈 | 成员在任务中查看消息、文件和差异，针对结果提出意见。待决审批有独立权限校验，处理一条后还要确认其他成员是否仍有请求待处理。 | [tasks](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/explanation/tasks.md) · [first-session](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/tutorials/first-session.md) |
| 自动会话 | 自动化可以创建新的运行上下文，任务历史串起机器上执行的过程和团队可以查看的产物。执行机的工作目录与共享任务文件应分开理解。 | [automation-sessions](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/guide/automation-sessions.md) |

### 运行路径与状态归属

Riptide UI、API 与工作站 daemon 分开部署。API 记录任务会话及工作区准备状态，daemon 的事件工作流负责持久发布，客户端通过同步集合读取产物。审批决定由 API 事务处理，不能由本地面板直接伪造执行完成。

**源码入口**　[准备状态](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-api/src/db/upsert-workspace-setup-row-for-task-session.ts) · [工作区说明](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-ui/src/lib/workspace-setup.ts) · [持久事件](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-daemon/src/effects/services/claude-sessions/workflows/process-events.ts) · [用量解析](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-daemon/src/agents/claudecode/token-usage.ts) · [审批事务](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-api/src/orpc/api/approvals/resolve.effect.ts) · [产物同步](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-daemon/src/collections/electric/artifacts.ts) · [差异评审](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/packages/ui/src/components/diff-review/code-view-stack.tsx)

## 最后一个审批完成后才恢复运行

团队里可能有多人处理同一会话的多个请求。某位成员批准一项操作之后，其他成员仍需要知道还有什么没处理，谁已经做过决定。

API 在事务中读取请求、核对授权及 pending 状态，写入决定和操作人，再统计会话内剩余的待决项。数量为零才把会话切回 running。另有按条件批量拒绝待决项的数据库操作。

**Loom 验收建议**　用两个窗口分别处理同一会话的两张卡。第一张关闭后仍显示等待，第二张处理后再更新会话。重放旧答复不能覆盖已有决定。

文档与实现　[README.md](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/README.md) · [resolve.effect.ts L67](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-api/src/orpc/api/approvals/resolve.effect.ts#L67) · [reject-pending-approvals.ts L15](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-api/src/db/reject-pending-approvals.ts#L15)

[检索该产品的文档](../sources.html#a14) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Electron / Tauri 外壳 + Web |
| U2 后台 | 本机或远程 daemon + 云端 API |
| U3 与本机 Agent 的通信 | Claude：官方 Agent SDK，挂载自己的 MCP 与 hooks；Codex：自建执行器 |
| U4 / U5 状态与审批 | hooks + 审批白名单 |
| U6 客户端与后台 | 云端 API；Electric 同步 Postgres |
| U7 存储 | Postgres（云端） |

### 实现细节

- **组件**：`apps/riptide-ui`（Web 与桌面共用界面）、`riptide-electron` / `riptide-native`（macOS 外壳）、`riptide-daemon`（在主机上运行会话）、`cli`（`humanlayer` 命令，也携带 daemon）、`riptide-api`（oRPC + Hono）、Electric 把 Postgres 同步到客户端。[README.md#L7-L23](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/README.md#L7-L23)
- **Agent**：Claude Code 通过 Agent SDK 运行并挂载 HumanLayer 自己的 MCP 与 hooks；Codex 走自建的 `execute-codelayer`。[agents/](https://github.com/humanlayer/humanlayer/tree/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-daemon/src/agents)
- **工作区配置**：仓库内 `.humanlayer/workspace.json`（团队共享）+ `.humanlayer/workspace.local.json`（本机覆盖），合并为有效配置；可声明多个仓库，各建一个 worktree，指定主仓库、`sourceRef`、要复制的本地文件和 setup 命令。[workspace-model.md](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/explanation/workspace-model.md)
- **远程 daemon**：API 分发工作，daemon 回传事件；主机休眠时等待输入的会话可继续，daemon 约两分钟无响应则把运行中或等待审批的会话标为失败。[remote-daemons.md](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/explanation/remote-daemons.md)

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | 部分（Claude、Codex） | — | — |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | — | — |
| B4 | 工具审批与权限档位 | ✓ 白名单 | — | — |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ？ | — | — |
| B8 | 内置终端 | ？ | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A01 | **多仓库 worktree**（A01 Worktree 隔离） | 一次为多个兄弟仓库建 worktree | A01：001、005、008、010、011、012、013、016、017、018 | 可借鉴（低优先级） |
| A02 | **Diff 评审与行内评论**（A02 Diff 审阅与行评论回送） | 变更文件树，全屏 diff，评论回送给 Agent | A02：005、008、009、010、012、016、018 | 可借鉴 |
| A11 | **审批白名单**（A11 审批规则） | 产物目录读写、特定命令前缀、评论 MCP 工具自动放行 | A11：001、003、018 | 可借鉴：配合「自动审核」 |
| A14 | **用量统计**（A14 用量与额度） | 统计 token 使用 | A14：001、002、007、010、013、015、017、019 | 可借鉴 |
| A19 | **任务产物同步**（A19 项目知识与规格） | 研究、设计、计划文档存为任务文件，可在线评论 | A19：007、013、017 | 可借鉴 |
| A24 | **自动化会话**（A24 定时任务与事件自动化） | `humanlayer automation run` 在 CI 中运行一个会话 | A24：001、002、003、004、008、009、010、011、012、013、015、018 | 可借鉴：`loom run` 已有同类能力 |
| A25 | **RPI 工作流**（A25 多 Agent 编排、团队、工作流） | 问题 → 调研 → 设计讨论 → 结构大纲 → 实现 → PR；另有 PRD/TDD、Oneshot、Freeform | A25：001、002、003、004、010、011、013、015 | 可借鉴：与 Loom 调研模式衔接 |
| A25 | **工作流 skills**（A25 多 Agent 编排、团队、工作流） | `/rpi:create-research` 等成对的 create / iterate 命令 | A25：001、002、003、004、010、011、013、015 | 可借鉴（作为提示模板） |
| A33 | **远程 daemon 与无头运行**（A33 远程、Web、手机访问） | Linux / Windows / 私网主机；只用远程主机 | A33：001、003、004、005、006、007、008、010、011、012、013、015、017 | 不适用（当前范围是本机） |
| A35 | **多人同时输入**（A35 多人协作） | 多个成员在同一个会话中提示 | A35：001、006 | 不适用 |
| A37 | **setup 命令与文件复制**（A37 项目脚本） | 新 worktree 自动运行 `bun install`，复制 `.env` 等 | A37：004、005、008 | 可借鉴 |
| A38 | **任务 > 会话两层模型**（A38 任务看板与任务模型） | 一个任务下多个阶段会话，共享产物与评论 | A38：005 | 可借鉴：Loom 项目下的对话可按任务分组 |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 共享 + 本机配置合并 | workspace.json / workspace.local.json | 可借鉴：Loom 项目设置可沿用此分层 |
| 集成 | GitHub issue、Linear、Jira、Slack 通知 | 不适用（当前） |

## 值得参考的实现

- **审批白名单**规则清晰，只放行低风险、可逆的操作：[whitelist.ts#L65-L95](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-daemon/src/agents/claudecode/whitelist.ts#L65-L95)
- **工作流阶段说明**：先确认事实再做设计，每个阶段产出可评审的短文档。[workflow-phases.md](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/docs/explanation/workflow-phases.md)
- **daemon 生命周期边界**：关闭本机 daemon 时只停自己启动的进程，不自动恢复被中断的工作。

## 不宜照搬

- 依赖云端 API 与 Postgres 同步；Loom 坚持本机优先。
- 范围过大（计费、组织、多 Lambda），只取任务模型、工作流和评审设计。
