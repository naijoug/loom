# OpenHands

[OpenHands/OpenHands](https://github.com/OpenHands/OpenHands) @ [`820efc5`](https://github.com/OpenHands/OpenHands/tree/820efc5da1f3ad1a87e093dcf9438f18c3b312d7)（2026-12-10）· 95.3k ★ · TypeScript（前端）+ Python（Agent）· MIT

> **初查记录（2026-12-10）**　原 All-Hands-AI/OpenHands。读取主仓库 README 与 `docs/`，以及 [OpenHands/software-agent-sdk](https://github.com/OpenHands/software-agent-sdk)（1.5k ★）的 README。

## 定位

**主仓库已经变成「Agent Canvas」**：自托管的编码 Agent 控制中心，可运行 OpenHands 自己的 Agent，也可运行 Claude Code、Codex、Gemini CLI、Pi、OpenCode 等任意 ACP Agent，后端可在本机、Docker、虚拟机或云端之间切换，并带 Slack、GitHub、Linear 等自动化。真正的 harness 在 Software Agent SDK 里，OpenHands CLI 和 OpenHands Cloud 都建在这个 SDK 上。[README.md](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/README.md)

星数记在主仓库名下，所以按 OpenHands 列入；从产品形态看，它已更接近 [ADE](../ade-products.md)。

## 功能全景与技术架构

**Agent Canvas → 选定的 Agent Server → Conversation 与 Workspace → 事件**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 选择后端 | Canvas 支持切换本机、远程和托管环境。后端决定文件在哪里、能访问哪些模型和工具。前端能作为独立应用，也能嵌入其他宿主。 | [architecture](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/docs/architecture.md) |
| 工作界面 | 对话、终端、文件和浏览器围绕同一执行环境显示，用户能观察工具结果并继续追问。设置和模型配置档由前端选择，真实执行由服务器负责。 | [architecture](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/docs/architecture.md) · [项目说明](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/README.md) |
| 运行类型 | 可使用原生 OpenHands SDK，也可选择外部 ACP Agent。后者的登录需在实际执行机具备，宿主负责查询认证状态和模型，不会把本机登录自动复制到容器。 | [ACP_AGENTS](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/docs/ACP_AGENTS.md) |
| 隔离与续接 | 本机模式直接使用本机文件权限。容器模式还要管理镜像、挂载、工作区和会话持久化。服务器存活不代表特定临时沙箱仍在。 | [SELF_HOSTING](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/docs/SELF_HOSTING.md) |
| 自动化和扩展 | 画布管理自动任务和集成入口，自动化服务处理触发。SDK 另有工具、技能、摘要压缩和确认策略，第三方 ACP 执行器的可用功能要单独核实。 | [architecture](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/docs/architecture.md) · [项目说明](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/README.md) |

### 运行路径与状态归属

前端通过 Agent Server 适配层和 Conversation API 发出命令，事件存储供界面订阅。独立 SDK 仓库实现 Agent、工作区、压缩器、MCP 与审批。把两个仓库一起阅读，才能区分 UI 上的后端选项与实际控制模型循环的组件。

**源码入口**　[ACP探测](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/src/api/acp-service/acp-service.api.ts) · [对话服务](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/src/api/conversation-service/agent-server-conversation-service.api.ts) · [后端适配](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/src/api/agent-server-adapter.ts) · [工作区类型](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/src/utils/workspace-mode.ts) · [自动化视图](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/src/manifests/automation-insights.ts) · [事件存储](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/src/stores/use-event-store.ts)

**独立 SDK**　[SDK执行器](https://github.com/OpenHands/software-agent-sdk/blob/09115bcf248786797ef8182d69d863caacf8dc04/openhands-sdk/openhands/sdk/agent/agent.py) · [历史压缩](https://github.com/OpenHands/software-agent-sdk/blob/09115bcf248786797ef8182d69d863caacf8dc04/openhands-sdk/openhands/sdk/context/condenser/llm_summarizing_condenser.py) · [确认策略](https://github.com/OpenHands/software-agent-sdk/blob/09115bcf248786797ef8182d69d863caacf8dc04/openhands-sdk/openhands/sdk/security/confirmation_policy.py) · [MCP工具](https://github.com/OpenHands/software-agent-sdk/blob/09115bcf248786797ef8182d69d863caacf8dc04/openhands-sdk/openhands/sdk/mcp/client.py) · [本机工作区](https://github.com/OpenHands/software-agent-sdk/blob/09115bcf248786797ef8182d69d863caacf8dc04/openhands-sdk/openhands/sdk/workspace/local.py)

## 先确定执行环境，再决定谁审批

Agent Canvas 选择外部 ACP Agent 时，需要确认执行机上的订阅登录或 API key。网页在本机打开，实际执行却可能在容器里。前端分别查询认证状态和可用模型，不能用“本机已登录”替远端作结论。

自有 SDK 单独提供始终确认、从不确认和按风险确认策略，还有摘要压缩器、项目指令文件发现和 MCP 客户端。SDK 能力与 Canvas 托管外部 ACP 时对方实际开放的能力需要分别展示。下列 SDK 证据另固定提交。

**Loom 验收建议**　切换执行后端后重新探测登录和模型。用已登录主机与空容器做对照，审批卡同时标明运行位置和负责执行的 Agent。

文档与实现　[ACP_AGENTS.md L57](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/docs/ACP_AGENTS.md#L57) · [acp-service.api.ts L111](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/src/api/acp-service/acp-service.api.ts#L111) · [SDK · confirmation_policy.py L27](https://github.com/OpenHands/software-agent-sdk/blob/09115bcf248786797ef8182d69d863caacf8dc04/openhands-sdk/openhands/sdk/security/confirmation_policy.py#L27) · [SDK · llm_summarizing_condenser.py](https://github.com/OpenHands/software-agent-sdk/blob/09115bcf248786797ef8182d69d863caacf8dc04/openhands-sdk/openhands/sdk/context/condenser/llm_summarizing_condenser.py) · [SDK · utils.py L356](https://github.com/OpenHands/software-agent-sdk/blob/09115bcf248786797ef8182d69d863caacf8dc04/openhands-sdk/openhands/sdk/skills/utils.py#L356) · [SDK · client.py](https://github.com/OpenHands/software-agent-sdk/blob/09115bcf248786797ef8182d69d863caacf8dc04/openhands-sdk/openhands/sdk/mcp/client.py)

[检索该产品的文档](../sources.html#h07) · [官方入口](https://docs.openhands.dev) · [官网原始索引](https://docs.openhands.dev/llms.txt) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | Python SDK（另有 TypeScript 与 REST）；`agent-canvas` 命令启动整套本机服务 |
| HU2 核心架构 | Agent Server（运行 Agent）+ 自动化后端 + 前端；可拆开部署 |
| HU3 模型层 | 任意 LLM；LLM profiles |
| HU4 工具执行与隔离 | 本机直接运行（文档警告拥有全部文件权限），或 Docker 沙箱；SDK 可用 Docker、Kubernetes 临时工作区 |
| HU5 会话存储 | Docker 卷是存储位置。SDK 文件持久化将 base_state.json 与 events/ 下按序号和 ID 命名的事件 JSON 分开，也可传入 FileStore。[文件布局](https://github.com/OpenHands/software-agent-sdk/blob/09115bcf248786797ef8182d69d863caacf8dc04/openhands-sdk/openhands/sdk/conversation/persistence_const.py#L3) · [恢复接口](https://github.com/OpenHands/software-agent-sdk/blob/09115bcf248786797ef8182d69d863caacf8dc04/openhands-sdk/openhands/sdk/conversation/state.py#L648) |
| HU6 前端形态 | Web（Agent Canvas）、CLI |
| HU7 对外接入 | Agent Server REST API；Python / TS SDK；对外部 Agent 是 ACP 客户端 |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1–HB3 | 文件、Shell、检索 | ✓ | SDK 工具 |
| HB4 | 权限与审批档位 | ✓ | SDK 支持始终、从不或按风险确认 |
| HB5 | 会话续接与历史 | ✓ | Conversation |
| HB6 | 上下文压缩 | ✓ | SDK 提供 LLM 摘要压缩器 |
| HB7 | 多模型 | ✓ | — |
| HB8 | 项目指令文件 | ✓ | SDK 发现 AGENTS.md、CLAUDE.md 等 |
| HB9 | 非交互模式 | ✓ | SDK、CLI |
| HB10 | MCP 客户端 | ✓ | SDK 包含 MCP 客户端 |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA28、HA29 | Agent Server 与 SDK | REST + SDK；工作区可在本机或临时容器 | — |
| HA41 | 多后端切换 | 同一前端切换本机、共享服务器、云端后端 | 不适用（当前） |
| HA35、HA37 | 自动化 | 定时或事件触发，接 Slack、GitHub、Linear、Notion | 不适用（当前） |
| — | **外部 ACP Agent** | 把 Claude Code、Codex 等当作可选 Agent。[ACP_AGENTS.md](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/docs/ACP_AGENTS.md) | 与 Loom 路线一致 |

## 值得参考的实现

- 自托管文档专门写了安全加固（`SELF_HOSTING.md`），对 Loom 将来若做远程访问有参考价值。

## 不宜照搬

- 默认「无沙箱」安装直接给 Agent 全部文件权限。
- 核心 Agent 已转移到 SDK 仓库，这个仓库的功能清单不能代表 OpenHands Agent 本身。
