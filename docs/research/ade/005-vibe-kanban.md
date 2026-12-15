# Vibe Kanban

[BloopAI/vibe-kanban](https://github.com/BloopAI/vibe-kanban) @ [`09576b3`](https://github.com/BloopAI/vibe-kanban/tree/09576b3e6589abe3ee11d090fc1abd506bc39272)（2026-12-05）· 29.0k ★ · Rust（Axum、SQLx + SQLite）+ React；Tauri 外壳 · Apache-2.0

> **初查记录（2026-12-10）**　项目已宣布停止维护（README 顶部的 sunsetting 公告），仍可作为实现参考。按固定提交通过 GitHub API 读取。

## 定位

「计划与评审优先」：用看板 issue 规划工作，就绪后为 issue 创建工作区，让 Agent 执行。每个工作区有自己的分支、终端和 dev server；评审 diff、行内评论回送给 Agent，开 PR 并合并。支持 10 多种 Agent。

## 功能全景与技术架构

**组织和项目 → Issue → 工作区与仓库副本 → 会话和执行 → PR**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 从需求开始 | 团队按组织和项目维护问题，列表和看板展示同一批工作。Issue 用来跟踪目标，工作区承载实际代码和运行，允许针对同一目标尝试不同实现。 | [issue-management](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/docs/issue-management.mdx) · [creating-workspaces](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/docs/workspaces/creating-workspaces.mdx) |
| 准备环境 | 工作区可以包含多个仓库，每个仓库选基线并建立工作树。配置安装、运行和清理脚本。跨前后端任务应分别检查仓库状态，避免把一个分支的结果当成全部交付。 | [multi-repo-sessions](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/docs/workspaces/multi-repo-sessions.mdx) · [creating-workspaces](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/docs/workspaces/creating-workspaces.mdx) |
| 执行与接管 | 在同一工作区开多个会话，选不同执行器、模型或配置。会话可以并行共享代码目录，终端和预览方便人工复查。新开对话不会自动隔离文件。 | [multi-repo-sessions](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/docs/workspaces/multi-repo-sessions.mdx) |
| 评审和交付 | 改动流更新文件列表和行统计。将行内意见汇总交回 Agent，复核后创建 PR、查看远端状态或处理分支。评审批注和提交归属要落到正确仓库。 | [reviewing-code](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/docs/reviewing-code.mdx) |
| 维护 | 归档用于整理列表，删除与回收空间影响本地文件。自托管还要区分本地执行服务、远端团队数据和认证。主仓库已说明维护状态，采用其接口前需考虑版本固定。 | [managing-workspaces](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/docs/workspaces/managing-workspaces.mdx) · [authentication](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/docs/cloud/authentication.mdx) |

### 运行路径与状态归属

Rust 服务从工作区输入解析多个 RepoWorktree，执行器把 CLI 活动统一为审批和事件。数据库保存工作区、会话与执行元数据，差异服务单独推送文件结果。队列服务的单条内存追问与数据库中的历史生命周期不同。

**源码入口**　[多仓组装](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/workspace-manager/src/workspace_manager.rs) · [工作树管理](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/worktree-manager/src/worktree_manager.rs) · [本机执行](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/local-deployment/src/container.rs) · [审批服务](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/services/src/services/approvals.rs) · [差异流](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/services/src/services/diff_stream.rs) · [PR接口](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/remote/src/routes/pull_requests.rs) · [Claude执行](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/executors/src/executors/claude.rs)

## 追问会覆盖还是累积

用户在运行期间填好下一条消息，附带本次执行的变体。会话路由提供提交、查询和撤销。界面能明确显示当前有没有待发内容。

`QueuedMessageService` 用会话 UUID 索引内存 DashMap，值含草稿与排队时间。同一会话再次插入会替换旧值，取走或取消都会移除条目。这个服务本身没有提供跨进程恢复的保证。

**Loom 验收建议**　如果产品只留一个位置，第二次发送前应显示“替换待发内容”。若要允许多条，需独立消息 ID、顺序和持久化。用两条追问加一次后台重启检验承诺。

文档与实现　[README.md](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/README.md) · [queue.rs L22](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/server/src/routes/sessions/queue.rs#L22) · [queued_message.rs L31](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/services/src/services/queued_message.rs#L31)

[检索该产品的文档](../sources.html#a05) · [官方入口](https://vibekanban.com/docs) · [官网原始索引](https://vibekanban.com/docs/llms.txt) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | React Web，Tauri 外壳 |
| U2 后台 | Rust（Axum）本机服务 |
| U3 与本机 Agent 的通信 | Claude：双向 stream-json；Codex：app-server；Copilot 等：ACP；其余各有执行器 |
| U4 / U5 状态与审批 | 协议事件；Claude 审批走 `--permission-prompt-tool=stdio` + PreToolUse hooks |
| U6 客户端与后台 | 本机 HTTP / WebSocket |
| U7 存储 | SQLite（SQLx） |

### 实现细节

- **Rust workspace**：`crates/executors`（各 Agent 执行器）、`services`（审批、diff 流、事件、PR 监视、排队消息、通知、文件搜索、worktree）、`db`（SQLite 与迁移）、`server`、`mcp`、`review`、`remote` / `relay-tunnel`（云端与中继）。前端在 `packages/web-core`、`local-web`。
- **执行器接口**：`StandardCodingAgentExecutor` 提供 `spawn` 和 `spawn_follow_up`（继续会话，可回到指定消息），以及能力声明（需要 setup 脚本、报告上下文用量等）。[executors/mod.rs#L309-L330](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/executors/src/executors/mod.rs#L309-L330)
- **Claude 执行器**：`--output-format=stream-json --input-format=stream-json --include-partial-messages --replay-user-messages`；需要审批或计划模式时用 `--permission-prompt-tool=stdio` 并注入 PreToolUse hooks；否则 `--dangerously-skip-permissions`。继续会话用 `--resume`，编辑早先消息用 `--resume-session-at <uuid>` 截断历史后继续。[claude.rs#L160-L195](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/executors/src/executors/claude.rs#L160-L195) · [#L365-L380](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/executors/src/executors/claude.rs#L365-L380)
- **其他执行器**：Codex 走 app-server JSON-RPC；Copilot 等走 ACP（`executors/acp/`，含注册表、权限、日志归一化）；Amp、Cursor、Droid、Gemini、Qwen 各有适配。
- **配置版本化**：`services/config/versions/v1…v8`，按版本迁移用户配置。

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ | **多 Agent 执行器**：Claude、Codex、Gemini、Copilot、Amp、Cursor、OpenCode、Droid、Qwen 等 | 已有（多适配） |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | — | — |
| B4 | 工具审批与权限档位 | ✓ 可选 | **审批服务**：执行器把工具审批交给服务层 | 已有 |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ？ | — | — |
| B8 | 内置终端 | ✓ | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A01、A37 | **Issue → 工作区**（A01 Worktree 隔离；A37 项目脚本） | 每个工作区一个分支、终端、dev server | A01：001、008、010、011、012、013、014、016、017、018；A37：004、008、014 | 可借鉴：worktree + 项目脚本 |
| A02 | **Diff 流与行内评论**（A02 Diff 审阅与行评论回送） | 实时 diff，评论发给 Agent | A02：008、009、010、012、014、016、018 | 可借鉴 |
| A03 | **停止时提醒提交**（A03 提交、推送与 PR） | Stop hook 检查未提交的改动 | A03：001、008、011、012、013、016、017、018 | 可借鉴 |
| A03 | **PR 生成与监视**（A03 提交、推送与 PR） | AI 写 PR 描述、监视 PR 状态 | A03：001、008、011、012、013、016、017、018 | 可借鉴（低优先级） |
| A06 | **排队消息**（A06 回合中排队 / 引导） | 每个会话一个内存待发位，新消息覆盖旧消息 | A06：001、008、012、018 | 可借鉴 |
| A07 | **回到指定消息继续**（A07 分叉、编辑早先消息） | `--resume-session-at` | A07：001、006、007、008、011、012、018 | 可借鉴 |
| A10 | **计划模式**（A10 计划评审） | Claude plan 模式，退出后切换权限 | A10：009 | 可借鉴 |
| A13 | **通知**（A13 通知与注意力分级） | `services` 中的通知服务 | A13：004、006、008、011、012、013、019 | 已有：Loom 有系统通知与菜单栏 |
| A28 | **MCP 服务**（A28 把 App 能力开放给外部 Agent） | 让外部 Agent 操作看板 | A28：001、004、008、009、011 | 不适用 |
| A33 | **云端与中继**（A33 远程、Web、手机访问） | 团队同步、远程访问 | A33：001、003、004、006、007、008、010、011、012、013、014、015、017 | 不适用 |
| A36 | **预览浏览器**（A36 内置浏览器与预览） | devtools、元素检查、设备模拟 | A36：003、004、008、010、011、012、013、015、018 | 不适用于当前范围 |
| A37 | **项目脚本**（A37 项目脚本） | setup、dev server、cleanup 脚本 | A37：004、008、014 | 可借鉴 |
| A38 | **看板 issue**（A38 任务看板与任务模型） | 创建、排序、分配；个人或团队 | A38：014 | 不适用（当前） |

## 值得参考的实现

- **Claude 双向 stream-json + `--replay-user-messages`**：用户消息回显后可确认已被 CLI 接收，与 Morph Code 的做法互相印证。
- **`--resume-session-at`** 实现「从某条消息重新来过」，比复制会话更直接。
- **配置版本迁移**：每个版本一个文件，便于审阅。

## 不宜照搬

- 无审批时默认 `--dangerously-skip-permissions`。
- 项目已停止维护，不要依赖它的后续演进。
