# Hermes Agent

[NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent) @ [`be5010b`](https://github.com/NousResearch/hermes-agent/tree/be5010b969805c1d447dd1f16d915016bf220502)（2026-12-10）· 270.1k ★ · Python（TUI 与桌面端为 TypeScript）· MIT（GitHub 标为 NOASSERTION）

> **初查记录（2026-12-10）**　读了 README，以及 `apps/docs/content/en/` 下的 developer-guide/architecture 和 user-guide/features 中 overview、memory、curator、skills、heartbeat、goals、codex-app-server-runtime、acp 各页的开头；其余只看了文件名。

## 定位

Nous Research 的「会成长的 Agent」：内置学习循环，从经验中创建技能、在使用中改进技能、提醒自己沉淀知识、搜索自己过去的对话，并逐步建立对用户的画像。两个入口：终端 `hermes`，以及 messaging gateway（Telegram、Discord、Slack、WhatsApp、Signal、Email、Home Assistant）。可以跑在 5 美元的 VPS 上，也可以跑在 GPU 集群或 serverless 上。[README.md](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/README.md)

## 助手如何跨会话积累经验

**CLI 或消息网关 → AIAgent → 回合循环、工具集和模型回退 → 历史与记忆**

[运行时与源码分层](../harness/002-hermes-agent.md) · [按主题查阅资料](../sources.html#h02)

| 个人助手能力 | 使用过程和边界 |
|---|---|
| 档案与渠道 | 按用户或用途分开配置档，终端和消息网关共用执行能力。每个渠道还要处理发送者、会话连续性和答复目标。 |
| 经验分层 | 常驻个人资料存偏好，通用记忆存长期事实，旧对话可按需检索。用于反复执行的方法进入技能，减少把全部旧过程带入每次请求。 |
| 编辑与整理 | 用户可以审阅长期信息变更。工具更新需绑定具体旧条目，批量处理也要防止覆盖刚被手改的内容。技能整理要保留来源和适用条件。 |
| 自动运行 | 自然语言任务进入计划系统，在不同于前台的时间运行，产物需要路由到指定目标。心跳是否发现事项与计划是否按时启动是两件事。 |
| 迁移与接续 | 迁移记忆、会话和技能后，还要逐项检查凭据、模型、渠道与工具。历史可读无法证明之前的服务连接仍然有效。 |

Gateway 接收和投递，AIAgent 执行，持久状态模块维护历史，记忆工具与技能工具分别负责事实和方法。下方案例说明两端同时编辑偏好时的保护条件。

## 批准一条长期记忆修改时如何避免误改

用户画像和通用记忆会随着使用变化。后台提出“替换旧偏好”后，用户可能先在别处编辑了同一项。审批卡上的旧值和确认时真正写入的目标必须一致。

工具暂存替换或删除请求时，先用旧文本找到完整条目并保存匹配结果。批量操作也逐条绑定。确认时如果原条目已经变化，设计要求拒绝旧决定，避免重复搜索误命中新条目。

**Loom 验收建议**　让两个客户端同时改一条偏好。后提交的界面展示旧值、当前值和拟写入值，重新确认前保留用户的新修改。

文档与实现　[memory.md](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/user-guide/features/memory.md) · [memory_tool.py L64](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/tools/memory_tool.py#L64)

[检索该产品的文档](../sources.html#h02) · [官方入口](https://hermes-agent.nousresearch.com/docs) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | CLI、React TUI（`ui-tui/`）、Electron 桌面端（`apps/desktop/`）、Web dashboard；社区另有 iOS、Mac 客户端（见排名页「周边生态」） |
| U2 常驻进程 | `hermes gateway start` 常驻；CLI 可单独运行 |
| U3 Agent loop | 自研 `AIAgent` 循环（`agent/conversation_loop.py`）；可选把 OpenAI 回合交给 Codex app-server |
| U4 模型 | Nous Portal、OpenRouter、OpenAI 等；provider routing、fallback、credential pools |
| U5 渠道 | 平台适配器插件（`plugins/platforms/`） |
| U6 控制面协议 | gateway 内部消息事件；ACP 服务端（stdio）；OpenAI 兼容 HTTP API |
| U7 存储与记忆 | SQLite + FTS5 存会话（含会话谱系）；`MEMORY.md`、`USER.md`；技能目录 `~/.hermes/skills/` |
| U8 执行隔离 | 多种终端后端（本地、Docker、SSH 等）；`execute_code` 在沙箱 RPC 中执行 |

数据流：CLI 输入 → `AIAgent.run_conversation()`；平台事件 → `Adapter.on_message()` → `GatewayRunner._handle_message()`；cron tick → 从 `jobs.json` 读取到期任务 → 新建一个无历史的 `AIAgent`。[architecture.md](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/developer-guide/architecture.md)

## 基础功能

| 编码 | 基础功能 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 多模型 | ✓ | `hermes model` 切换；辅助任务（视觉、压缩）有独立的 fallback | 不适用 |
| B2 | IM 渠道 | ✓ | CLI 与消息平台共用一套斜杠命令（`/new`、`/model`、`/retry`、`/undo`、`/compress`、`/usage`） | 可借鉴（CLI 与 GUI 命令一致） |
| B3 | 持久记忆 | ✓ | `MEMORY.md` 上限 2200 字符，`USER.md` 上限 1375 字符；会话搜索 | 不适用 |
| B4 | 工具 | ✓ | 40 多个工具，按 toolset 分组、按平台开关 | — |
| B5 | 技能 | ✓ | 渐进披露，兼容 agentskills.io；Agent 可增删改任何技能 | — |
| B6 | 定时任务 | ✓ | 自然语言或 cron 表达式；可挂技能、投递到任意平台、暂停 / 恢复 | 可借鉴 |
| B7 | 会话 | ✓ | `/retry`、`/undo`；SQLite 会话谱系 | — |
| B8 | 审批与访问控制 | ✓ | 命令审批、私信配对、容器隔离 | — |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| A01 | `SOUL.md` 与 `/personality` | `SOUL.md` 是 system prompt 的第一段；可按会话切换人格预设 | 不适用 |
| A03、A07 | 技能自改进与 Curator | Agent 解决新问题后存为技能；Curator 统计技能的查看、使用、修补次数，按 active → stale → archived 迁移，并定期让辅助模型提出合并建议 | 不适用 |
| A09 | 从其他 Agent 导入 | `hermes setup` 检测 `~/.openclaw`、`~/.claude`、`~/.codex`、`~/.cursor`，先预览再导入人格、记忆、技能、命令白名单、渠道设置；API key 需加 `--migrate-secrets` 才导入 | 可借鉴（ADE A17） |
| A10 | `/loop` | `/heartbeat` 已并入 `/loop … --later --forever` | 可借鉴 |
| A12 | `/goal` | 每回合后由一个轻量评审模型判断目标是否达成，未达成就自动续写；文档说明灵感来自 Codex CLI 的 `/goal`（Ralph loop） | 可借鉴（ADE A23） |
| A14 | 检查点 | 修改文件前自动给工作目录快照，`/rollback` 回退 | 可借鉴（ADE A08） |
| A15 | `delegate_task` | 子 Agent 有独立上下文、受限 toolset 和自己的终端，默认最多 10 个并发 | 不适用（当前） |
| A17 | Codex app-server runtime | 可选：OpenAI 回合交给 Codex app-server，以使用 ChatGPT 订阅；终端、文件编辑、沙箱、MCP 都由 Codex 执行；默认关闭，不自动切换 | 已有（Loom 本就用 app-server） |
| A22 | 桌面端 | Electron | 不适用 |
| A25 | 语音 | Voice mode、唤醒词「Hey Hermes」、十种 TTS | 不适用 |
| A28、A29 | MCP、插件 | 插件分三类：普通插件、记忆 provider、context engine | — |
| A30 | 对外接口 | OpenAI 兼容 API server；ACP 服务端，在 VS Code、Zed、JetBrains 中显示工具活动和 diff | 参考 |
| A33 | 用量 | `/usage`、`/insights --days N` | 见 ADE A14 |

## 值得参考的实现

1. **`/goal` 的停止判定**：主模型不判断自己是否完成，交给一个轻量 judge 模型检查最后一条回复。Loom 做「会话目标与自动继续」时，可以复用这一点：用便宜模型判定，并设置次数上限。[goals.md](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/user-guide/features/goals.md)
2. **导入其他 Agent**：自动检测已知目录，先预览、再导入，密钥需要显式开关。Loom 导入 `~/.claude/projects` 等原生会话时可以照这个流程。
3. **Codex app-server 作为可选 runtime**：同一个产品里，「自带 loop」和「把回合交给 Codex」并存，按 provider 选择。说明 app-server 已是第三方产品接 Codex 的标准做法，与 Loom 的选择一致。[codex-app-server-runtime.md](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/user-guide/features/codex-app-server-runtime.md)
4. **技能生命周期**：用使用次数驱动 active → stale → archived，避免 Agent 生成的技能无限堆积。[curator.md](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/user-guide/features/curator.md)

## 不宜照搬

- 推荐通过 Nous Portal 订阅统一走模型和工具网关；Loom 不应引入自己的计费中转。
- 记忆字符上限很紧，依赖 Agent 自觉整理，对编码场景帮助有限。
