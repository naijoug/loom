# OpenClaw

[openclaw/openclaw](https://github.com/openclaw/openclaw) @ [`b87ff56`](https://github.com/openclaw/openclaw/tree/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29)（2026-12-10）· 396.0k ★ · TypeScript（Node）· MIT

> **初查记录（2026-12-10）**　仓库很大（约 6.5 万个文件），只按固定提交读取 Markdown 文档，主要是 `docs/concepts/` 与 `docs/tools/`。

> 作为个人 Agent 的完整笔记见 [personal-agent/001-openclaw.md](../personal-agent/001-openclaw.md)；这里只看 harness 一面。

## 定位

个人 AI 助理，不是专门的编码 Agent。本机 Gateway 是控制面，用户从 WhatsApp、Telegram、Slack、iMessage 等 20 多个渠道，以及 macOS / iOS / Android 应用和 Control UI 与它对话。它把「Agent 运行时」做成可替换的层：自带运行时之外，Codex、Claude CLI、Copilot 都可以作为 harness 插进来。[README.md](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/README.md)

## 功能全景与技术架构

**渠道与设备 → Gateway 路由 → 内置或插件运行时 → 工具与事件**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 接收请求 | Gateway 按渠道、账号、聊天目标和绑定选择 Agent，计算会话键。私聊、群和话题可以采用不同隔离方式，跨渠道延续身份需要明确配置。 | [channel-routing](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/channels/channel-routing.md) · [session](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/concepts/session.md) |
| 装配回合 | 选择运行时和模型，解析工作区、系统上下文、可用技能与历史。默认引擎负责尝试循环，换成外部 harness 后，压缩、取消和工具时机要看对应适配器。 | [agent-runtime-architecture](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/agent-runtime-architecture.md) · [agent-loop](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/concepts/agent-loop.md) |
| 执行与控制 | 模型产生调用后按工具策略检查，结果与调用成对返回。消息可以在执行边界引导，子任务有独立活动与完成通知，用户仍从原会话追踪结果。 | [agent-loop](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/concepts/agent-loop.md) · [agent-runtime-architecture](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/agent-runtime-architecture.md) |
| 能力边界 | 技能说明按需读取，插件注册运行时或工具。沙箱决定动作发生在哪里，工具策略决定可用动作，两者需配合核对，尤其是工作区挂载和跨会话操作。 | [skills](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/tools/skills.md) · [sandboxing](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/gateway/sandboxing.md) |
| 主动运行 | Cron 保存计划，选择主会话事件或独立运行，再配置投递。主会话沿用已有历史，独立任务更适合不希望干扰当前对话的例行检查。 | [cron-jobs](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/automation/cron-jobs.md) |

### 运行路径与状态归属

Gateway 管连接、会话定位与定时器，插件加载器注册功能。内置执行器使用 agent-core 驱动模型与工具，具体供应商适配和会话持久化位于不同模块。一次请求有输入、运行尝试和输出投递三个可能独立失败的阶段。

**源码入口**　[网关启动](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/src/gateway/server.ts) · [模型循环](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/packages/agent-core/src/agent-loop.ts) · [会话数据](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/src/gateway/session-utils-store.ts) · [插件加载](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/src/plugins/loader-runtime-core.ts) · [定时服务](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/src/cron/service.ts) · [记忆索引](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/extensions/memory-core/src/memory/manager.ts)

跨设备、长期记忆与主动任务见[个人助手视角](../personal-agent/001-openclaw.md)。

## 纠正指令到达时，哪些动作已经无法撤回

用户在执行中补一句“只做分析”。默认引导会尝试交给当前运行，接收失败则保留原队列顺序。Slack 私聊默认走后续回合。Discord 群组里来自不同用户的普通请求也可能拆成独立回合。

串行批次先让首个可执行调用启动，之后在检查点读取新消息，未启动的尾部调用可以跳过并补齐合成结果。并行批次一起发出。等待后台命令时可以提前结束等待，后台任务仍可能稍后返回。

**Loom 验收建议**　在同一次纠正后分别展示已运行、跳过、仍在后台三种状态。不要把“已发送纠正”显示为“原操作已取消”，回放时也要保留跳过原因。

文档与实现　[queue-steering.md L20](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/concepts/queue-steering.md#L20) · [agent-loop-steering.ts L43](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/packages/agent-core/src/agent-loop-steering.ts#L43) · [stream-steering.ts](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/packages/agent-core/src/stream-steering.ts)

[检索该产品的文档](../sources.html#h01) · [官方入口](https://docs.openclaw.ai) · [官网原始索引](https://docs.openclaw.ai/llms.txt) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | TypeScript / Node 24+，安装脚本或 npm；依赖 `@earendil-works/pi-tui` |
| HU2 核心架构 | Gateway 常驻进程；Control UI、CLI、TUI、伴生应用都连 Gateway |
| HU3 模型层 | 分四层：provider（认证、模型发现）、model、agent runtime（`openclaw`、`codex`、`claude-cli`、`copilot` 等）、channel。[agent-runtimes.md](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/concepts/agent-runtimes.md) |
| HU4 工具执行与隔离 | 主会话默认在宿主执行；`tools.exec.host` 决定在哪执行，`tools.exec.mode` 决定怎样审批；可配沙箱 |
| HU5 会话存储 | Gateway 管理，按 Agent 使用 SQLite 存运行时会话与记录。旧 sessions.json 属于迁移源。[目录约定](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/concepts/session.md#L365) · [路径解析](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/src/config/sessions/session-sqlite-target-paths.ts#L37) |
| HU6 前端形态 | IM 渠道、Control UI（Web）、TUI、CLI、桌面与手机应用 |
| HU7 对外接入 | Gateway RPC：`agent` 立即返回 `runId`，`agent.wait` 等终态；事件分 `assistant`、`tool`、`lifecycle` 三路。[agent-loop.md](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/concepts/agent-loop.md)；`openclaw mcp serve` 让 Codex、Claude Code 作为 MCP 客户端接入渠道会话 |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1 | 文件读写与编辑 | ✓ | `apply-patch` 等工具 |
| HB2 | Shell 执行 | ✓ | `exec`，有前台、后台与轮询 |
| HB3 | 代码检索 | ？ | 定位不是编码，未单独核实 |
| HB4 | 权限与审批档位 | ✓ | permission modes，推荐 `auto`；`openclaw approvals get` 列出生效策略来源 |
| HB5 | 会话续接与历史 | ✓ | session、session-search |
| HB6 | 上下文压缩 | ✓ | compaction、session pruning |
| HB7 | 多模型 | ✓ | 多 provider + 可换 runtime |
| HB8 | 项目指令文件 | ✓ | workspace 的 `AGENTS.md`、`SOUL.md` 人设 |
| HB9 | 非交互模式 | ✓ | `openclaw agent` |
| HB10 | MCP 客户端 | ✓ | `tools/mcp.md` |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA10 | **回合中引导** | 默认 `steer` 模式把新消息送进运行中的回合；串行工具调用里，已开始的调用跑完，尚未开始的跳过，并补上合成结果「为处理新消息而跳过」，保证每个工具调用都有结果；并行批次不跳过。[queue-steering.md](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/concepts/queue-steering.md) | 可借鉴：Loom 做 steer 时的边界规则 |
| HA01、HA31 | 子 Agent、swarm、并行专家通道 | `tools/subagents`、`tools/swarm.md`、`parallel-specialist-lanes.md` | — |
| HA13 | 目标 | `tools/goal.md`、standing intents | — |
| HA14 | 记忆 | active memory、memory search、「dreaming」整理记忆 | 不适用 |
| HA21、HA23 | 审批规则、自动审核 | exec approvals；`tools/autoreview.md` | 已有自动审核 |
| HA33 | 托管 worktree | `concepts/managed-worktrees.md` | 可借鉴 |
| HA08 | 浏览器与设备 | 浏览器控制、Chrome 扩展、屏幕、相机等设备节点 | 不适用 |
| HA36 | IM 渠道 | 20 多个渠道；陌生私信先配对 | 不适用 |
| HA35 | 定时与自动化 | `docs/automation` | 不适用（当前） |
| HA40 | 模型回退 | model failover、retry | — |
| HA38 | 用量 | usage tracking | 可借鉴 |
| HA44 | 语音 | TTS、语音节点 | 不适用 |
| — | **外部 harness 走 ACP** | `sessions_spawn({ runtime: "acp" })` 运行 Claude Code、Cursor、OpenCode、Gemini CLI 等；Codex 默认走原生 app-server 插件，不走 ACP。[acp-agents.md](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/docs/tools/acp-agents.md) | 与 Loom 的接入路线相同 |
| — | 侧问 | `tools/btw.md` | 可借鉴 |
| — | 循环检测 | `tools/loop-detection.md` | 可借鉴 |

## 值得参考的实现

- **运行时分层**：provider、model、runtime、channel 四层分开配置，「换 harness 不换别的」。Loom 的 Agent 设置可以同样区分「谁登录 / 用哪个模型 / 谁跑循环」。
- **steer 的工具边界**：跳过的工具调用要补合成结果，模型才不会以为工具已执行。
- **`agent` 受理即返回 + `agent.wait`**：与 Loom 的 `run.start` / `run.subscribe` 模式一致，可对照错误与超时字段。

## 不宜照搬

- 主会话默认在宿主执行工具，面向个人助理而非代码仓库，Loom 应保持更保守的默认。
- 渠道、设备节点、更新检查与遥测超出 Loom 范围。
