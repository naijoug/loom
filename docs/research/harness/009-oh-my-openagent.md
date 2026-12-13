# OmO（Oh My OpenAgent）

[code-yeongyu/oh-my-openagent](https://github.com/code-yeongyu/oh-my-openagent) @ [`5f04539`](https://github.com/code-yeongyu/oh-my-openagent/tree/5f045390e73e84a9e956654553e47655d8b31b70)（2026-12-10）· 71.4k ★ · TypeScript · SUL-1.0（可读源码，非 OSI 开源许可）

> **初查记录（2026-12-10）**　原 oh-my-opencode。读取 README 与 `docs/guide/`、`docs/reference/` 的目录和概览。

## 定位

「多模型 Agent 编排 harness」。最初是 OpenCode 插件；**OmO 5.0 起有独立的 `omo` 命令（OmO Native），运行在 senpi 上——它自己维护的 pi 分支**；OpenCode 版和 Codex 版另行发布。[README.md](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/README.md)、[overview.md](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/guide/overview.md)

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
| HU4 工具执行与隔离 | 有 computer-run 沙箱的威胁模型文档（？具体机制） |
| HU5 会话存储 | 继承 pi（？） |
| HU6 前端形态 | TUI、桌面 |
| HU7 对外接入 | `omo-json`、remote SDK、远程会话（见 `docs/reference/`）（？未逐份核实） |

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
