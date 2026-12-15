# OmO（Oh My OpenAgent）

[code-yeongyu/oh-my-openagent](https://github.com/code-yeongyu/oh-my-openagent) @ [`5f04539`](https://github.com/code-yeongyu/oh-my-openagent/tree/5f045390e73e84a9e956654553e47655d8b31b70)（2026-12-10）· 71.4k ★ · TypeScript · SUL-1.0（可读源码，非 OSI 开源许可）

> **初查记录（2026-12-10）**　原 oh-my-opencode。读取 README 与 `docs/guide/`、`docs/reference/` 的目录和概览。

## 定位

「多模型 Agent 编排 harness」。最初是 OpenCode 插件；**OmO 5.0 起有独立的 `omo` 命令（OmO Native），运行在 senpi 上——它自己维护的 pi 分支**；OpenCode 版和 Codex 版另行发布。[README.md](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/README.md)、[overview.md](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/guide/overview.md)

## 功能全景与技术架构

**Native 主会话 → 模型档和任务分类 → 专职 Agent 或并行工作流 → 验证**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 发行形态 | 独立 omo 使用 senpi。OpenCode 插件与 Codex 集成各有配置及安装路径。迁移时要核对技能、模型和会话来源，不能假定插件的全部 Hook 会在 Native 触发。 | [overview](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/guide/overview.md) · [migrating-from-opencode](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/guide/migrating-from-opencode.md) |
| 模型分配 | 启动时按模型档和已连接供应商选择主模型，可固定具体模型。类别 worker 和专职 Agent 各有选择链，运行中失败后的重试由底座处理。 | [agent-model-matching](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/guide/agent-model-matching.md) |
| 目标与计划 | Ultrawork 适合给出目标后持续处理。也可先通过访谈澄清约束并产出计划，批准后在原会话执行。计划中的清单用于跟踪剩余工作。 | [overview](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/guide/overview.md) · [orchestration](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/guide/orchestration.md) |
| 并行与团队 | 工作流把大任务拆成有依赖的小任务，互不依赖的部分可并行。团队模式默认关闭，开启后才使用对应的多参与者协调方式。 | [team-mode](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/guide/team-mode.md) · [workflows](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/guide/workflows.md) |
| 监督 | 后台 worker、只读建议者和主会话承担不同责任。OpenCode 插件的待办续跑器会检查中止、待回答问题和停滞情况，不能用任务数量直接决定重启。 | [overview](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/guide/overview.md) · [orchestration](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/guide/orchestration.md) |

### 运行路径与状态归属

Native 的模型注册表、计划清单和 senpi 会话读取分别承担选型、进度和历史检索。技能 MCP 连接有独立管理器。下方后台管理器与空闲 Hook 属于 OpenCode 包，和 Native 的任务实现分别标示。

**源码入口**　[senpi历史](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/memory-core/src/search/senpi-session-provider.ts) · [插件后台任务](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/omo-opencode/src/features/background-agent/manager.ts) · [插件续接](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/omo-opencode/src/hooks/todo-continuation-enforcer/idle-event.ts) · [模型注册](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/senpi-task/src/agents/agent-model-registry.ts) · [技能MCP](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/mcp-client-core/src/skill-mcp-manager/manager.ts) · [计划清单](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/boulder-state/src/plan-checklist.ts)

## 待办未完成时是否应该自动继续

长任务还有待办时，空闲事件可以触发后续提示。若 Agent 刚向用户提问、上一条助手消息被中止或内部接续仍待响应，自动追问会打断正常流程。

这里核的是 OmO 的 OpenCode 插件。空闲处理器读取会话状态、未完成计数和停止原因，结合停滞检测后才进入继续提示注入。该实现不能直接外推给 Native 或 Codex 发行版。

**Loom 验收建议**　同样显示空闲时再区分等待用户、已停止和可继续。用用户主动停止、连续无进展和等待澄清验证自动继续不会夺回控制。

文档与实现　[README.md](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/README.md) · [idle-event.ts L28](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/omo-opencode/src/hooks/todo-continuation-enforcer/idle-event.ts#L28) · [continuation-injection.ts](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/omo-opencode/src/hooks/todo-continuation-enforcer/continuation-injection.ts)

[检索该产品的文档](../sources.html#h09) · [官方入口](https://omo.dev/docs) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | 原生 `omo` 二进制（校验和）；npm 包名 `omo-ai` |
| HU2 核心架构 | senpi（pi 分支）+ `omo daemon`（`rpc/rpc.sock`）；桌面线程与子任务挂在 rpc host 上 |
| HU3 模型层 | `/login` 支持 Claude、ChatGPT、Kimi、GLM 订阅；按意图选「模型档」，可精确钉住模型；每个模型配一份调过的系统提示 |
| HU4 工具执行与隔离 | 桌面 computer.run 的模型脚本默认采用 vm，可选择 QuickJS 独立 worker。该设置只针对脚本，不能外推到任意 shell。[运行选项](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/senpi-desktop-service/src/run/runtime.ts#L31) · [执行线程](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/senpi-desktop-service/src/run/sandbox/worker.ts#L1) |
| HU5 会话存储 | senpi 会话日志使用 JSONL，检索适配器读取会话头和事件 |
| HU6 前端形态 | TUI、桌面 |
| HU7 对外接入 | omo remote 通过本机设备服务访问同账号的其他机器，可列举、发送、切模型或中断。CLI 和 TUI 复用 Remote SDK。[远程会话](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/reference/remote-sessions.md) · [程序接口](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/reference/omo-remote-sdk.md) · [命令入口](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/omo-native/remote-cli.ts) |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。HB1–HB10 继承 pi，未逐项核实；与 pi 不同，它有子 Agent 和计划。

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA31 | **ultrawork 与 mass ulw** | 提示里加 `ulw`：先读代码、计划、逐步验证、在真实界面检查结果。`mass ulw` 把任务拆成一张 Agent 图，每部分用最合适的模型 | — |
| HA01 | 按任务类型路由的委派 | 主 Agent 经 `task` 工具委派；视觉任务、深度推理等各有模型 | — |
| HA02 | 访谈式计划 | `/ulw-plan` 访谈后出计划，`/ulw-execute` 在同一会话执行 | 可借鉴 |
| HA14、HA23 | **Kibitzer 记忆** | 记忆是一个 Markdown 的 git 仓库；一个便宜的小模型坐在旁边读历史，在主 Agent 重复犯错前提醒 | 可借鉴：旁路小模型 |
| HA09 | 并行工具调用 | 相互独立的工具调用合成一个小程序一次跑完 | — |
| — | 修复工具参数 | 执行前修正格式错误的工具参数 | — |
| — | 等待即订阅 | 等构建、部署时订阅事件，不轮询 | — |
| HA15 | 迁移 | `omo setup` 从 OpenCode 版或 LazyCodex 迁移 key、provider、MCP、技能、模型选择 | — |
| HA31 | Team mode、workflows | `guide/team-mode.md`、`guide/workflows.md` | — |
| HA08 | 电脑操控 | `guide/computer-use.md` | 不适用 |
| — | `omo doctor` | 显示各类任务你的 provider 能否运行 | 可借鉴 |

## 值得参考的实现

- **旁路小模型**：主 Agent 之外用一个便宜模型做提醒与记忆检索，和 oh-my-pi 的 advisor 思路相近。

## 不宜照搬

- 许可证不是 OSI 开源，Loom 不应复制其代码。
- 「hundreds of agents」的大规模扇出会快速消耗额度，与 Loom 本机、可控的定位不符。
