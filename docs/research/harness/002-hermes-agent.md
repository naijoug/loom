# Hermes Agent

[NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent) @ [`be5010b`](https://github.com/NousResearch/hermes-agent/tree/be5010b969805c1d447dd1f16d915016bf220502)（2026-12-10）· 270.1k ★ · Python（另有 Node TUI、桌面应用）· MIT

> **初查记录（2026-12-10）**　只读取 README 与 `apps/docs/content/en/` 下的用户指南、开发者指南。

> 作为个人 Agent 的完整笔记见 [personal-agent/002-hermes-agent.md](../personal-agent/002-hermes-agent.md)；这里只看 harness 一面。

## 定位

Nous Research 的通用 Agent，主打「自我改进」：从经验中生成技能、使用中改进技能、主动整理记忆。可在终端、TUI、桌面应用和十多个消息平台上使用，任意模型可选。提供从 OpenClaw 迁移的工具。[README.md](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/README.md)

## 功能全景与技术架构

**CLI 或消息网关 → AIAgent → 回合循环、工具集和模型回退 → 历史与记忆**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 选择入口 | 终端适合互动调试，Gateway 把多个消息平台接入同一运行框架。配置档分隔模型、工具和持久状态，后台任务还需有明确的回送渠道。 | [architecture](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/developer-guide/architecture.md) |
| 执行一轮 | 组装系统提示和历史后进入迭代，准备模型请求、解析调用、分派工具、收集结果。超限、截断和供应商失败有不同恢复路径，失败后不应再提交已经执行过的动作。 | [agent-loop](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/developer-guide/agent-loop.md) |
| 长期学习 | 有限容量的通用记忆和用户资料随新会话载入。历史检索找旧过程，技能则保存以后可以复用的方法。先展示技能名称和说明，匹配任务后再读取完整内容。 | [memory](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/user-guide/features/memory.md) · [skills](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/user-guide/features/skills.md) |
| 工具选择 | 按场景组合工具集，子任务可接收独立目标。付费 Tool Gateway 能代管部分外部服务，本地可配置工具和该托管服务的依赖不同。 | [architecture](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/developer-guide/architecture.md) · [tool-gateway](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/user-guide/features/tool-gateway.mdx) |
| 计划 | 自然语言或 cron 表达式配置自动任务。调度器负责到点执行与接收者，模型循环复用正常工具链。跟踪时要分别看是否触发、是否有结果以及是否投递。 | [cron](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/user-guide/features/cron.md) |

### 运行路径与状态归属

`run_agent.py` 是门面，`conversation_loop.py` 实施迭代，各 turn 模块分开处理请求、错误和恢复。Gateway 管会话与消息，hermes_state 管持久历史，调度器和技能工具可以离开前台聊天运行。压缩后的当前输入与完整历史分开维护。

**源码入口**　[Agent门面](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/run_agent.py) · [网关运行](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/gateway/run.py) · [工具分组](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/tools/toolsets.py) · [状态存储](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/hermes_state.py) · [计划执行](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/cron/scheduler.py) · [技能工具](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/tools/skills_tool.py) · [上下文压缩](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/agent/context_compressor.py) · [对话循环](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/agent/conversation_loop.py)

记忆写入与技能整理见[个人助手视角](../personal-agent/002-hermes-agent.md)。

## 长任务中怎样压缩上下文

连续查日志再修代码时，大块工具输出比用户指令更快耗尽上下文。压缩器优先缩减旧工具输出，用迭代摘要承接较早的交互，并为近期对话单独保留预算。

预算会随可用空间变化，局部估算参与摘要和尾部裁剪。开发文档区分供应商报告的用量与实际可读摘要长度。摘要请求失败或卡住后，会话进入冷却，常规阈值触发暂缓，避免每条输入都重试。

**Loom 验收建议**　时间线记录压缩原因、是否成功、保留范围和用量来源。模拟摘要服务连续超时，检查原历史仍可查看，下一次发送不会无限等待。

文档与实现　[context-compression-and-caching.md L146](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/developer-guide/context-compression-and-caching.md#L146) · [context_compressor.py L1](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/agent/context_compressor.py#L1)

[检索该产品的文档](../sources.html#h02) · [官方入口](https://hermes-agent.nousresearch.com/docs) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | Python 3.14 + Node；安装脚本、MSIX、Termux APT |
| HU2 核心架构 | Agent 循环 + 消息 gateway；TUI 经 gateway 通信 |
| HU3 模型层 | 自有 provider 层；provider 路由、回退、同一 provider 多把密钥轮换；Claude 一小时前缀缓存 |
| HU4 工具执行与隔离 | 本机执行，也可插入其他终端环境；有出网隔离（egress）与密钥源插件（1Password、Bitwarden） |
| HU5 会话存储 | SQLite（`messages.id` 作为持久地址）；trajectory 格式可导出 |
| HU6 前端形态 | CLI、TUI、桌面、Web dashboard、消息平台 |
| HU7 对外接入 | 三条协议：ACP（stdio JSON-RPC，给 IDE）；TUI gateway JSON-RPC（stdio 或 WebSocket，给自定义宿主，能控制会话、斜杠命令、审批和流事件）；OpenAI 兼容 HTTP + SSE。[programmatic-integration.md](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/apps/docs/content/en/developer-guide/programmatic-integration.md) |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1 | 文件读写与编辑 | ✓ | — |
| HB2 | Shell 执行 | ✓ | 终端工具 |
| HB3 | 代码检索 | ✓ | — |
| HB4 | 权限与审批档位 | ✓ | 命令白名单（迁移工具也搬运「approval patterns」） |
| HB5 | 会话续接与历史 | ✓ | 会话存储与恢复文档 |
| HB6 | 上下文压缩 | ✓ | 压缩、micro-compaction |
| HB7 | 多模型 | ✓ | 300+ 模型 |
| HB8 | 项目指令文件 | ✓ | `.hermes.md`、`AGENTS.md`、`CLAUDE.md`、`SOUL.md`、`.cursorrules` |
| HB9 | 非交互模式 | ✓ | batch processing |
| HB10 | MCP 客户端 | ✓ | stdio、HTTP |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA17 | **自学习技能** | 从经验生成技能、使用中改进；兼容 agentskills.io | 不适用 |
| HA14 | 记忆 | `MEMORY.md`、`USER.md`，可接外部记忆后端 | 不适用 |
| HA11 | 检查点 | 改文件前自动快照工作目录，`/rollback` 回退 | 可借鉴 |
| HA12 | **重写早先回合** | `prompt.submit` 带 `truncate_before_user_ordinal` 或 `truncate_before_row_id` 截断历史；必须带 `confirm_truncate`；截空要 `confirm_empty_truncate`；截掉多于一个用户回合要 `confirm_deep_truncate` | 可借鉴：Loom「编辑早先消息」的接口设计 |
| HA01 | 子 Agent | `delegate_task`，默认最多 10 个并发，独立上下文与工具集 | — |
| HA09 | Code mode | `execute_code`：模型写 Python 经 RPC 调用工具，多步合成一回合 | — |
| HA16 | Hooks | gateway hooks 与 plugin hooks（拦截工具、指标、护栏） | — |
| HA35 | 定时任务 | 自然语言或 cron，可暂停、编辑，结果推送到任意平台 | 不适用（当前） |
| HA32 | 多模型混合 | mixture-of-agents | — |
| HA33 | Git worktree | `git-worktrees.md` | 可借鉴 |
| HA36 | IM 渠道 | 多个消息平台、bot 模式 | 不适用 |
| HA06、HA08 | LSP、浏览器 | LSP 功能页；Browserbase、Browser Use、本机 CDP | — |
| HA44 | 语音 | 语音模式、唤醒词、10 种 TTS | 不适用 |
| HA15 | 从其他 Agent 迁移 | 从 OpenClaw 导入人设、记忆、技能、白名单、渠道设置 | — |
| — | 批量轨迹 | 并行跑大量提示，生成 ShareGPT 格式训练数据 | 不适用 |

## 值得参考的实现

- **截断历史要显式确认**：区分「编辑上一条」和「深度回退」，深度回退要求先问用户。Loom 做编辑早先消息时可沿用这种分级确认。
- **三种协议按用途分工**：IDE 用 ACP，自定义宿主用 gateway JSON-RPC，通用 Web 前端用 OpenAI 兼容 HTTP。

## 不宜照搬

- 自我修改技能与记忆的「学习循环」会改变 Agent 行为，难以复现，不适合 Loom 的只读 Research。
- 通用助理的渠道、宠物、皮肤等功能超出 Loom 范围。
