# Codex

[openai/codex](https://github.com/openai/codex) @ [`3ce49ef`](https://github.com/openai/codex/tree/3ce49efb2151da65cd03d45b6ba46441b7edcfcd)（2026-12-10）· 137.9k ★ · Rust · Apache-2.0

> **初查记录（2026-12-10）**　仓库内 `docs/` 大多只指向官网，主要依据 crate 列表、各 crate 的 README、`codex-rs/app-server/README.md` 和 `app-server-protocol/src/protocol/common.rs` 里的方法名。

## 定位

OpenAI 的终端编码 Agent，可用 ChatGPT 订阅或 API key。同一 Rust 内核驱动 TUI、`codex exec`、app-server（ChatGPT 桌面与 IDE 扩展所用）和云任务。

## 对话回退与文件恢复分开设计

选定一个回合后，`thread/revert` 以 `beforeTurnId` 为不包含的边界，移除该回合及以后历史。官方接口要求持久化的分页线程，临时线程和旧格式不支持。本地文件保持原样。历史里的 `ThreadRolledBack` 事件仍能回放，旧的 `thread/rollback` 请求已经移除。

本地存储实现为保留的前缀建立新 rollout，旧文件保持不变，通过 SQLite 中的路径切换到新记录。该层要求没有活动写入器。协议把 `thread/queue` 系列列为实验方法，初始化时需声明 `capabilities.experimentalApi`。Loom 当前初始化只送 `clientInfo`。

**Loom 验收建议**　用含文件改动的三轮对话验证第二轮回退。重读后只剩首轮，磁盘文件不变，另给文件恢复选项。队列在未协商或服务拒绝时回到本机待发，避免重复发送。

文档与实现　[README.md L842](https://github.com/openai/codex/blob/3ce49efb2151da65cd03d45b6ba46441b7edcfcd/codex-rs/app-server/README.md#L842) · [common.rs L695](https://github.com/openai/codex/blob/3ce49efb2151da65cd03d45b6ba46441b7edcfcd/codex-rs/app-server-protocol/src/protocol/common.rs#L695) · [ThreadRevertParams.ts L5](https://github.com/openai/codex/blob/3ce49efb2151da65cd03d45b6ba46441b7edcfcd/codex-rs/app-server-protocol/schema/typescript/v2/ThreadRevertParams.ts#L5) · [revert_thread.rs L15](https://github.com/openai/codex/blob/3ce49efb2151da65cd03d45b6ba46441b7edcfcd/codex-rs/thread-store/src/local/revert_thread.rs#L15) · [recorder.rs L76](https://github.com/openai/codex/blob/3ce49efb2151da65cd03d45b6ba46441b7edcfcd/codex-rs/rollout/src/recorder.rs#L76) · [官方协议](https://learn.chatgpt.com/docs/app-server) · [Loom 初始化](../../../src/Core/LoomCore/Agents/CodexAdapter.swift#L48)

[检索该产品的文档](../sources.html#h04) · [官方入口](https://learn.chatgpt.com/docs) · [官网原始索引](https://learn.chatgpt.com/docs/llms.txt) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | Rust 单二进制；安装脚本、npm、Homebrew |
| HU2 核心架构 | `codex-core` + 约 140 个 crate：`app-server`、`exec`、`tui`、`thread-store`、`rollout`、`memories`、`execpolicy`、`hooks`、`skills`、`plugin`、`worktree`、`agent-roles`、`message-board`、`code-mode`、`realtime-webrtc`、`otel` 等 |
| HU3 模型层 | OpenAI Responses API 为主；model-provider 配置，支持 Ollama、LM Studio、Bedrock、GCP |
| HU4 工具执行与隔离 | **OS 沙箱**：macOS Seatbelt；Linux bubblewrap + seccomp（保留旧 Landlock 实现）；Windows 独立沙箱服务；网络代理与网络策略。[linux-sandbox/README.md](https://github.com/openai/codex/blob/3ce49efb2151da65cd03d45b6ba46441b7edcfcd/codex-rs/linux-sandbox/README.md) |
| HU5 会话存储 | JSONL rollout，SQLite 保存本地线程的路径指针 |
| HU6 前端形态 | TUI；ChatGPT 桌面、IDE 扩展经 app-server |
| HU7 对外接入 | **app-server**（stdio JSON-RPC，另有 daemon 与远程客户端）；`codex exec --json`；`codex mcp-server` |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1 | 文件读写与编辑 | ✓ | `apply-patch` |
| HB2 | Shell 执行 | ✓ | 后台终端可列出、清理、终止（`thread/backgroundTerminals/*`） |
| HB3 | 代码检索 | ✓ | `file-search` |
| HB4 | 权限与审批档位 | ✓ | 审批策略 × 沙箱策略 |
| HB5 | 会话续接与历史 | ✓ | `thread/resume`、`thread/list`、`thread/search` |
| HB6 | 上下文压缩 | ✓ | `thread/compact/start` |
| HB7 | 多模型 | 部分 | 以 OpenAI 为主，可配其他 provider |
| HB8 | 项目指令文件 | ✓ | `AGENTS.md` |
| HB9 | 非交互模式 | ✓ | `codex exec` |
| HB10 | MCP 客户端 | ✓ | `rmcp-client`，支持 OAuth 登录 |

## 附加功能（app-server 方法）

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA10 | **引导与排队** | `turn/steer`；`thread/queue/add`、`list`、`update`、`reorder`、`delete`、`start` | 先协商实验队列能力 |
| HA12 | 分叉 | `thread/fork` | 可直接接入 |
| HA11 | 回退 | `thread/revert` 限持久化分页历史，文件不变 | 分开提供文件恢复 |
| HA13 | 目标 | `thread/goal/set`、`get`、`clear` | 可直接接入 |
| HA34 | 评审 | `review/start` | 可直接接入 |
| HA02 | 计划 | `turn/plan/updated`、`thread/prepareApprovedPlan`；collaboration mode 模板 | 可借鉴 |
| HA38 | 用量与额度 | `thread/tokenUsage/updated`、`account/rateLimits/read` | 可直接接入 |
| — | 回合 diff | `turn/diff/updated` | 可直接接入：本回合改动面板 |
| HA14 | 记忆 | `memories` 两阶段读写；`thread/memory/read`、`thread/memoryMode/set` | 不适用 |
| HA21 | **执行策略** | `execpolicy`：Starlark `prefix_rule(pattern, decision, justification, match, not_match)`，决策 `allow` / `prompt` / `forbidden`；`match` 示例在加载时校验，相当于规则的单元测试。[execpolicy/README.md](https://github.com/openai/codex/blob/3ce49efb2151da65cd03d45b6ba46441b7edcfcd/codex-rs/execpolicy/README.md) | 可借鉴 |
| HA23 | 模型审核（Guardian） | `thread/guardianReview`；被拒操作可人工批准 | 已有自动审核 |
| HA16、HA17、HA20 | Hooks、技能、插件 | 管理员可在 `requirements.toml` 设 `allow_managed_hooks_only` | Loom 启动时已关闭 hooks、plugins |
| HA31 | 多 Agent | `agent-roles`、`message-board`（可作为 MCP 服务暴露） | — |
| HA09 | Code mode | `code-mode` 系列 crate | — |
| HA41 | 云任务 | `cloud-client`、远程环境挂接 | 不适用 |
| HA44 | 实时语音 | `thread/realtime/*` | 不适用 |
| HA39 | 遥测 | OTel，可由管理员托管配置 | — |

## 值得参考的实现

- **按版本协商能力**。协议已有引导、分叉和用量等入口。实验队列需要握手，回退有线程格式限制，文件恢复还需宿主另行实现。
- **规则自带测试**：execpolicy 的 `match` / `not_match` 示例在加载时验证，规则写错立即失败。Loom 做审批白名单时可采用。

## 不宜照搬

- 很多方法标为 experimental，Loom 接入时要按 `capabilities.experimentalApi` 协商并准备降级。
