# Vibe Kanban

[BloopAI/vibe-kanban](https://github.com/BloopAI/vibe-kanban) @ [`09576b3`](https://github.com/BloopAI/vibe-kanban/tree/09576b3e6589abe3ee11d090fc1abd506bc39272)（2026-12-05）· 29.0k ★ · Rust（Axum、SQLx + SQLite）+ React；Tauri 外壳 · Apache-2.0

> 项目已宣布停止维护（README 顶部的 sunsetting 公告），仍可作为实现参考。按固定提交通过 GitHub API 读取。

## 定位

「计划与评审优先」：用看板 issue 规划工作，就绪后为 issue 创建工作区，让 Agent 执行。每个工作区有自己的分支、终端和 dev server；评审 diff、行内评论回送给 Agent，开 PR 并合并。支持 10 多种 Agent。

## 架构

- **Rust workspace**：`crates/executors`（各 Agent 执行器）、`services`（审批、diff 流、事件、PR 监视、排队消息、通知、文件搜索、worktree）、`db`（SQLite 与迁移）、`server`、`mcp`、`review`、`remote` / `relay-tunnel`（云端与中继）。前端在 `packages/web-core`、`local-web`。
- **执行器接口**：`StandardCodingAgentExecutor` 提供 `spawn` 和 `spawn_follow_up`（继续会话，可回到指定消息），以及能力声明（需要 setup 脚本、报告上下文用量等）。[executors/mod.rs#L309-L330](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/executors/src/executors/mod.rs#L309-L330)
- **Claude 执行器**：`--output-format=stream-json --input-format=stream-json --include-partial-messages --replay-user-messages`；需要审批或计划模式时用 `--permission-prompt-tool=stdio` 并注入 PreToolUse hooks；否则 `--dangerously-skip-permissions`。继续会话用 `--resume`，编辑早先消息用 `--resume-session-at <uuid>` 截断历史后继续。[claude.rs#L160-L195](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/executors/src/executors/claude.rs#L160-L195) · [#L365-L380](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/executors/src/executors/claude.rs#L365-L380)
- **其他执行器**：Codex 走 app-server JSON-RPC；Copilot 等走 ACP（`executors/acp/`，含注册表、权限、日志归一化）；Amp、Cursor、Droid、Gemini、Qwen 各有适配。
- **配置版本化**：`services/config/versions/v1…v8`，按版本迁移用户配置。

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 看板 issue | 创建、排序、分配；个人或团队 | 不适用（当前） |
| Issue → 工作区 | 每个工作区一个分支、终端、dev server | 可借鉴：worktree + 项目脚本 |
| 多 Agent 执行器 | Claude、Codex、Gemini、Copilot、Amp、Cursor、OpenCode、Droid、Qwen 等 | 已有（多适配） |
| 审批服务 | 执行器把工具审批交给服务层 | 已有 |
| 计划模式 | Claude plan 模式，退出后切换权限 | 可借鉴 |
| 排队消息 | 回合进行中输入的后续消息 | 可借鉴 |
| 回到指定消息继续 | `--resume-session-at` | 可借鉴 |
| Diff 流与行内评论 | 实时 diff，评论发给 Agent | 可借鉴 |
| 停止时提醒提交 | Stop hook 检查未提交的改动 | 可借鉴 |
| PR 生成与监视 | AI 写 PR 描述、监视 PR 状态 | 可借鉴（低优先级） |
| 预览浏览器 | devtools、元素检查、设备模拟 | 不适用于当前范围 |
| 项目脚本 | setup、dev server、cleanup 脚本 | 可借鉴 |
| MCP 服务 | 让外部 Agent 操作看板 | 不适用 |
| 云端与中继 | 团队同步、远程访问 | 不适用 |

## 值得参考的实现

- **Claude 双向 stream-json + `--replay-user-messages`**：用户消息回显后可确认已被 CLI 接收，与 Morph Code 的做法互相印证。
- **`--resume-session-at`** 实现「从某条消息重新来过」，比复制会话更直接。
- **配置版本迁移**：每个版本一个文件，便于审阅。

## 不宜照搬

- 无审批时默认 `--dangerously-skip-permissions`。
- 项目已停止维护，不要依赖它的后续演进。
