# AstrBot

[AstrBotDevs/AstrBot](https://github.com/AstrBotDevs/AstrBot) @ [`a00a06e`](https://github.com/AstrBotDevs/AstrBot/tree/a00a06e7b3a0e308fd4219f245cb295ad4669617)（2026-12-10）· 48.2k ★ · Python · AGPL-3.0

> **初查记录（2026-12-10）**　只读了 README，并按关键词统计了文件树。README 较短，多数功能只能从目录名推断，表中标为「目录」。

## 定位

「一站式 Agent 聊天机器人平台」，接入 QQ、微信、飞书、钉钉、Telegram、Slack 等 IM。面向个人陪伴、智能客服和社群运营，强调「陪伴与能力不应对立」。生态以插件为中心：3000 多个插件可一键安装。[README.md](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/README.md)

## 功能全景与技术架构

**平台适配器 → 分阶段检查 → 插件或模型 → 工具与装饰 → 原渠道**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 连接平台 | 把各 IM 的消息、发送者和群身份转换为统一事件，管理员可通过插件增加新平台。角色、群白名单、唤醒和限流应在模型调用前处理。 | [plugin-platform-adapter](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/docs/zh/dev/plugin-platform-adapter.md) |
| 技能与插件 | 插件可处理事件或引入能力，Skill 整理一类任务的流程及配套资源。工具真实执行仍依赖模型能力、运行环境和许可。 | [skills](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/docs/zh/use/skills.md) · [plugin-platform-adapter](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/docs/zh/dev/plugin-platform-adapter.md) |
| 工具扩展 | MCP 把外部服务的一组工具加入可选项。本机电脑操作和隔离环境的可见文件、资源复用及错误范围不同，不能把平台管理员权限直接等同于执行批准。 | [mcp](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/docs/zh/use/mcp.md) · [astrbot-agent-sandbox](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/docs/zh/use/astrbot-agent-sandbox.md) |
| 知识和历史 | 知识库管理检索候选，对话压缩负责缩短旧消息与调用结果。前者补充新材料，后者控制当前窗口，两者不能证明会自动学习个人偏好。 | [context-compress](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/docs/zh/use/context-compress.md) |
| 管理与开放 | 定时接口创建未来工作，回复再交给平台适配器。OpenAPI 按资源和具体动作划分所需范围，授权管理机器人与授权高影响操作应分别核实。 | [openapi-scopes](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/docs/zh/dev/openapi-scopes.md) |

### 运行路径与状态归属

PipelineScheduler 驱动有序阶段，平台、Star 插件与模型供应商各有管理器。技能、Cron 和知识检索是独立服务。输出装饰和实际发送排在任务处理之后，因此工具执行成功仍可能发生平台投递失败。

**源码入口**　[阶段调度](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/pipeline/scheduler.py) · [定时管理](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/cron/manager.py) · [技能元数据](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/skills/skill_manager.py) · [知识检索](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/knowledge_base/retrieval/manager.py) · [平台加载](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/platform/manager.py) · [插件管理](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/star/star_manager.py) · [模型供应商](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/provider/manager.py)

## 群消息如何到达插件和模型

群里一条消息要先满足唤醒、白名单、会话启用、限流与内容检查，之后才进入预处理、插件或模型处理。发送前还有结果装饰阶段，能做前缀或语音等转换。

调度器和阶段顺序独立。技能管理器处理技能元数据与路径，技能说明可按需加载。`FutureTaskTool` 对接定时模块，知识库另有检索管理器。能确认知识检索，尚不能把它等同于自动维护个人画像。

**Loom 验收建议**　在诊断页标出消息停在哪一阶段。用未唤醒、超过限额、插件已处理三条消息验证它们不会全被归为“模型无响应”。

文档与实现　[skills.md](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/docs/zh/use/skills.md) · [stage_order.py L3](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/pipeline/stage_order.py#L3) · [scheduler.py](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/pipeline/scheduler.py) · [skill_manager.py L145](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/skills/skill_manager.py#L145) · [cron_tools.py](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/astr_agent_runtime/tools/cron_tools.py) · [manager.py](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/knowledge_base/retrieval/manager.py)

[检索该产品的文档](../sources.html#p05) · [官方入口](https://docs.astrbot.app) · [官网原始索引](https://docs.astrbot.app/sitemap.xml) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | Web ChatUI；独立仓库的桌面端 AstrBot-desktop；第三方启动器支持多实例 |
| U2 常驻进程 | uv tool 安装的服务；Docker；宝塔、1Panel、CasaOS 面板部署；雨云一键托管 |
| U3 Agent loop | 唤醒、会话检查、限流、插件或 LLM、装饰与发送 |
| U5 渠道 | IM 适配器；QQ 侧依赖 NapCatQQ 等社区框架 |
| U8 执行隔离 | Agent Sandbox：隔离执行代码和 shell，会话级复用资源 |

## 基础功能

| 编码 | 本产品 | 说明 |
|---|---|---|
| B1 多模型 | ✓ | 主流模型服务 |
| B2 IM 渠道 | ✓ | 国内 IM 覆盖广 |
| B3 记忆 | 部分 | 知识库检索已核，跨会话画像未核 |
| B4 工具 | ✓ | 沙箱执行代码与 shell |
| B5 技能 | ✓ | SKILL.md、资源与技能管理器 |
| B6 定时 | ✓ | FutureTaskTool 与 Cron 管理器 |
| B7 会话 | ✓ | — |
| B8 访问控制 | ✓ | [命令过滤器](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/star/filter/permission.py) 区分成员、管理员和群管理员。工具执行确认另行判断 |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| A08、A29 | 插件市场 | 3000 多个插件，一键安装 | 不适用 |
| A18 | Agent Sandbox | 隔离执行，会话级复用 | 参考 |
| A22 | 桌面端 | 主要用于 ChatUI，不建议用于服务器场景 | 不适用 |
| A32 | Web ChatUI | — | 不适用 |
| 目录 | 子 Agent、TTS / STT、MCP、computer use、浏览器 | 只在文件树中看到 | — |

## 对 Loom

定位是群聊机器人平台，与 Loom 的本机编码工作台差距最大，参考价值低。除了桌面端与服务分离，还可参考分阶段记录消息处理结果的做法。

## 不宜照搬

- AGPL-3.0，不能借用代码。
