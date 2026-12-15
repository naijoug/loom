# QwenPaw

[agentscope-ai/QwenPaw](https://github.com/agentscope-ai/QwenPaw) @ [`8095e16`](https://github.com/agentscope-ai/QwenPaw/tree/8095e16973e1a7bc49fceb90a09beda35488d585)（2026-12-10）· 38.7k ★ · Python · Apache-2.0

> **初查记录（2026-12-10）**　只读了 README（含 News）。

## 定位

阿里 AgentScope 团队的「个人 AI 助手」：本地或云端部署，用技能和插件扩展，接入各类渠道。特点是自带端侧模型 QwenPaw-Flash（2B–35B-A3B，专为 Agent 任务训练）和本地 runtime，不需要 API key 也能跑。安全功能在同类中最全。[README.md](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/README.md)

## 功能全景与技术架构

**渠道与控制台 → AgentScope 执行 → 上下文、审批和工具服务 → 历史与记忆**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 入口和角色 | 为不同 Agent 分配渠道、工作区、模型和技能。渠道接收、停止及投递由统一管理器协调，切换消息平台时仍要确定最终处理的身份。 | [architecture](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/website/public/docs/architecture.en.md) · [channels](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/website/public/docs/channels.en.md) |
| 历史展开 | 默认 scroll 策略把旧回合移出当前窗口，在 SQLite 保留原文，并留可展开的索引。工作记忆是当前输入，情景记忆来自原文记录，ReMe 另外把长期事实整理为可检索摘要。 | [context](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/website/public/docs/context.en.md) |
| 网页与委派 | 浏览器工具访问页面。作为 ACP 客户端，可把任务委派给已经配置并启用的 runner；作为 ACP 服务端，外部应用可以反过来驱动 QwenPaw。 | [browser](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/website/public/docs/browser.en.md) · [acp-integration](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/website/public/docs/acp-integration.en.md) |
| 审批与自动化 | 定时任务可按时执行并回到渠道。直接由用户触发的操作和子任务委派可以使用不同身份政策，控制台应能展示请求归属和已处理结果。 | [cron](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/website/public/docs/cron.en.md) · [channels](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/website/public/docs/channels.en.md) |
| 实例管理 | 备份与恢复可以创建、导出、导入实例快照。恢复后还要确认渠道、模型凭据和外部运行程序是否存在，不能只看对话文件恢复成功。 | [backup](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/website/public/docs/backup.en.md) |

### 运行路径与状态归属

Agent 主循环负责推理和工具请求，ChannelManager 管投递，ApprovalService 绑定身份。ScrollContextManager 管原文和当前窗口，ReMe 管长期事实。ACP 服务端与外部委派入口位于交互边界，彼此的能力需要分别协商。

**源码入口**　[审批服务](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/src/qwenpaw/app/approvals/service.py) · [渠道管理](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/src/qwenpaw/app/channels/manager.py) · [Agent执行](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/src/qwenpaw/agents/react_agent.py) · [ReMe记忆](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/src/qwenpaw/agents/memory/reme_light_memory_manager.py) · [定时钩子](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/src/qwenpaw/hooks/cron/cron_hook.py) · [原文窗口](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/src/qwenpaw/agents/context/scroll/manager.py) · [ACP服务](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/src/qwenpaw/agents/acp/server.py)

## 同一 Agent 下谁能代为确认

多入口共享一个 Agent 时，可能既有子任务委派，也有用户直接触发的操作。审批服务为两者设置不同的身份约束，避免把能看见会话直接当作能代表请求者。

统一服务管理待决和已完成请求。AGENT 策略保留 Agent 委派语义，`EXACT_REQUESTER` 要求核对请求身份，显式管理员例外。参与核对的身份包括会话、根会话、用户、渠道和 Agent。

**Loom 验收建议**　在同一项目切换账号、切换 IM 群或从子任务返回父会话后重试旧卡片。拒绝时说明该回到哪个身份处理，不泄漏其他账号的请求内容。

文档与实现　[README.md](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/README.md) · [service.py L36](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/src/qwenpaw/app/approvals/service.py#L36) · [approval_coordinator.py](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/src/qwenpaw/app/app_services/approval_coordinator.py)

[检索该产品的文档](../sources.html#p06) · [官方入口](https://qwenpaw.agentscope.io/docs) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | 浏览器 Console（`127.0.0.1:8088`）、TUI、桌面端（Beta） |
| U2 常驻进程 | `qwenpaw app`；Docker 镜像，数据、密钥、备份分三个 volume |
| U3 Agent loop | AgentScope；Codex、Qoder 后端作为可选插件 |
| U4 模型 | QwenPaw Local runtime + QwenPaw-Flash；Ollama、LM Studio；14+ 云厂商；按 Agent 路由模型 |
| U5 渠道 | 钉钉、飞书、微信、Discord、Telegram、iMessage、QQ；2.3.0 起渠道也做成插件 |
| U7 存储与记忆 | 三层：工作上下文、完整原文历史、自我进化的个人知识库（[ReMe](https://github.com/agentscope-ai/ReMe)） |
| U8 执行隔离 | 内核级 Sandbox |

## 基础功能

B1–B8 均具备。审批与访问控制最细：Tool Guard、File Guard、Skill Scanner、Access Policy，危险命令在执行前拦截。

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| A05 | 知识库 | ReMe 驱动，对话和资料持续沉淀 | 不适用 |
| A09 | PawPort | 导入 Codex、Qoder 的数据（2.2.2） | 参考（ADE A17） |
| A14 | 工作区检查点 | 2.1.0 | 见 ADE A08 |
| A15、A16 | 多 Agent、子 Agent | 独立 Agent 各有记忆与技能；运行时生成子 Agent | 不适用 |
| A17 | Codex / Qoder 集成 | 作为可选插件后端；ACP 用于跨系统编排 | 已有 |
| A18、A21 | 沙箱与安全扫描 | 内核级 Sandbox、Skill Scanner | 参考 |
| A26 | Browser-use、Computer-use | 2.1.0 | 不适用 |
| A34 | QwenPaw Hub | 自托管多用户（2.2.0） | 不适用 |
| — | 统一文件工作区 | 项目文件和 Agent 文件统一导航、预览、编辑、diff | 参考（ADE A02） |
| — | Advisor Mode | 大小模型协作（2.3.0） | 参考 |
| — | Piccolo 本地决策模型 | 2.3.0 | 不适用 |

## 值得参考的实现

- **Docker 数据分卷**：配置记忆、密钥、备份三个 volume 分开，密钥不与普通数据一起备份。Loom 的 Application Support 目录也可把凭据类文件单独存放、排除出导出包。
- **统一文件工作区带 diff**：与 ADE 调研中 Loom 最大的缺口（diff 审阅）是同一类功能。

## 不宜照搬

- 云端一键部署入口在 ModelScope Studio 时要求用户手动设为非公开，否则他人可控制实例，默认值不安全。
