# OpenCode

[anomalyco/opencode](https://github.com/anomalyco/opencode) @ [`c9b5584`](https://github.com/anomalyco/opencode/tree/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2)（2026-12-10）· 232.3k ★ · TypeScript（Effect；另有 Rust CLI 包）· MIT

> **初查记录（2026-12-10）**　原 sst/opencode。仓库较大，稀疏克隆失败，按固定提交经 GitHub API 读取文件树和 `services/site/src/docs/content/` 的英文文档。描述的是 V2。

## 定位

开源编码 Agent，TUI、桌面应用（Beta）、Web 都是同一个服务的客户端。内置 `build`（全权限）与 `plan`（只读）两个主 Agent 和一个 `general` 子 Agent。[README.md](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/README.md)

## 功能全景与技术架构

**TUI、桌面、Web 或 ACP → 服务端会话 → 模型和工具 → SQLite 与文件快照**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 初始化 | 先选目标目录、模型和 Agent。项目指令文件提供长期约束，可复用命令支持参数和位置替换。选择不同 Agent 时工具许可也可能变化。 | [commands](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/commands.mdx) · [instructions](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/instructions.mdx) |
| 工具和权限 | 动作及资源一起匹配有序规则，最后匹配项生效。目录范围、外部文件、Agent 自己的规则和平台策略都影响结论。MCP 提供的是可调用工具，仍需经过权限判断。 | [permissions](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/permissions.mdx) · [mcp-servers](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/mcp-servers.mdx) |
| 连续对话 | 服务端维护会话与消息，客户端可从不同入口进入。接近窗口上限时生成摘要，并在旁边保留近期原文，默认约 15000 token，避免仅凭摘要继续编辑。 | [compaction](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/compaction.mdx) |
| 撤销与恢复 | 步骤开始和结束时尝试捕获文件状态。暂存撤销时就可能写回文件，提交新提示才确定历史变化。快照不全时要单独提示可能无法恢复的路径。 | [snapshots](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/snapshots.mdx) |
| 外部集成 | 命令行、服务 API、SDK 与 ACP 面向不同宿主。ACP 接收编辑器会话和权限交互，插件与 MCP 则给 OpenCode 增加能力，二者调用方向不同。 | [acp](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/cli/acp.mdx) · [mcp-servers](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/mcp-servers.mdx) |

### 运行路径与状态归属

HTTP 处理器与 ACP 适配器面向外部，核心会话模块处理提示、压缩与权限。SQLite 存对话和投影，Snapshot 服务负责文件树比较与写回，不能由一条数据库回滚替代两者。

**源码入口**　[会话路由](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/packages/server/src/handlers/session.ts) · [提示处理](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/packages/core/src/session/prompt.ts) · [历史压缩](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/packages/core/src/session/compaction.ts) · [权限决策](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/packages/core/src/permission.ts) · [ACP入口](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/packages/cli/src/acp/agent.ts) · [快照服务](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/packages/core/src/snapshot.ts) · [数据库](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/packages/core/src/database/database.ts)

## 撤销、反悔、正式改写的三个时刻

用户撤销一轮后，可以先查看文件变化、修改提示或反悔。服务端把待确认的撤销和最终提交分开。选择只改对话时，文件恢复集合的计算也会变化。

第一次暂存保留原快照，连续撤销复用它。按路径计算目标树，恢复文件并生成差异，再发布 Staged 事件。清除时用原快照恢复涉及的路径并发布 Cleared。数据库层使用 SQLite，本地连接设置 WAL。

**Loom 验收建议**　撤销两次后点重做，文件和消息应一起回到正确基准。预览中明确文件是否已写回磁盘，不能等到提交新提示后才告知。

文档与实现　[snapshots.mdx L11](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/snapshots.mdx#L11) · [commands.mdx](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/commands.mdx) · [revert.ts L36](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/packages/core/src/session/revert.ts#L36) · [database.ts L40](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/packages/core/src/database/database.ts#L40)

[检索该产品的文档](../sources.html#h03) · [官方入口](https://opencode.ai/docs) · [官网原始索引](https://opencode.ai/docs/llms.txt) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | TypeScript；安装脚本、npm、Homebrew、Nix |
| HU2 核心架构 | 客户端-服务端：`packages/core` 引擎、`packages/server` HTTP 服务；`opencode service` 装为后台服务，`opencode serve` 前台运行 |
| HU3 模型层 | models.dev 目录 + AI SDK；**Claude Agent** provider 在本机运行 Claude Code，只借用它调模型，工具、权限、压缩、子 Agent 仍由 OpenCode 负责。[claude-agent.mdx](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/claude-agent.mdx) |
| HU4 工具执行与隔离 | 本机执行，靠权限规则约束；有 network、policies 配置 |
| HU5 会话存储 | SQLite（本地连接启用 WAL） |
| HU6 前端形态 | TUI、桌面、Web（`opencode web`，可远程访问与配对） |
| HU7 对外接入 | HTTP API + TypeScript 客户端 / SDK；`opencode acp`（ACP，stdio）；`opencode run`（`--format json`）；插件（TS，另有 Rust 插件 ABI） |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1 | 文件读写与编辑 | ✓ | Read、Edit、Write、Patch |
| HB2 | Shell 执行 | ✓ | Shell，另有持久 PTY |
| HB3 | 代码检索 | ✓ | Glob、Grep（ripgrep） |
| HB4 | 权限与审批档位 | ✓ | 有序规则，见 HA21 |
| HB5 | 会话续接与历史 | ✓ | `opencode session` |
| HB6 | 上下文压缩 | ✓ | 自动 + 手动；可提前在后台写好摘要；默认保留约 15000 token 近期对话 |
| HB7 | 多模型 | ✓ | 多 provider，模型变体如 `#high` |
| HB8 | 项目指令文件 | ✓ | `AGENTS.md`（instructions 文档） |
| HB9 | 非交互模式 | ✓ | `opencode run`，有 CI 用法 |
| HB10 | MCP 客户端 | ✓ | mcp-servers 文档 |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA21 | **有序权限规则** | `{action, resource, effect}` 三元组，`allow` / `ask` / `deny`，最后匹配的规则生效；例如 shell 默认 ask、`git status *` 放行、`git push *` 拒绝。[permissions.mdx](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/permissions.mdx) | 可借鉴 |
| HA11 | **快照撤销** | 每个模型步骤前后尝试获取快照，获取失败时该步可能无法恢复文件。`/undo` 暂存撤销时即写回文件并恢复原提示，提交新提示才确定撤销，之前可用 `/redo` 取消。[snapshots.mdx](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/services/site/src/docs/content/snapshots.mdx) | 可借鉴 |
| HA01、HA02、HA19 | Agent 定义 | Markdown 定义 Agent（提示、模型、权限、`mode: subagent`），项目目录逐级向上发现 | 可借鉴 |
| HA04、HA05 | 网页与图像 | Webfetch、Websearch、图像生成、附件 | — |
| HA09 | Code mode | `Execute` 工具（`packages/codemode`） | — |
| HA33 | Worktree | `Worktrees` 工具与 `core/src/worktree` | 可借鉴 |
| HA08 | 浏览器 | 内置浏览器工具 | 不适用 |
| HA17、HA18、HA20 | 技能、命令、插件 | skills、commands、plugins（CLI / server / GUI 三类） | — |
| HA38 | 用量 | `opencode stats` | 可借鉴 |
| HA41 | 远程访问 | Web 访问、SSH、配对 | 不适用（当前） |
| — | 格式化器 | 写文件后自动运行项目格式化器 | 可借鉴 |

## 值得参考的实现

- **服务优先**：TUI 也只是客户端，任何前端拿到同样的会话。Loom 目前用 ACP 或 `run --format json` 驱动 OpenCode，若需要撤销、会话列表等能力，可评估改走它的 HTTP API。
- **撤销放回提示**：撤销后把原提示放回输入框，「改提示重跑」一步完成。
- **Claude Agent 桥接**：只借用另一个 harness 的模型调用，工具与权限留在自己手里。说明 harness 之间的边界可以切在「模型调用」这一层。

## 不宜照搬

- `build` 默认全权限，Loom 应保持「问我」为默认。
