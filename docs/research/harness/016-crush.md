# Crush

[charmbracelet/crush](https://github.com/charmbracelet/crush) @ [`262d1d9`](https://github.com/charmbracelet/crush/tree/262d1d998ec7d564e0999438b024f9e8a0b24619)（2026-12-10）· 29.3k ★ · Go · FSL-1.1-MIT（两年后转 MIT 的源码可用许可）

> **初查记录（2026-12-10）**　读取 README 与 `docs/`。

## 定位

Charm 出品的终端编码 Agent，界面精致，LSP 是核心能力。可从单进程切成「后台服务 + 多个 TUI 客户端」。

## 功能全景与技术架构

**终端客户端 → 本地或共享后端 → 工作区会话 → LSP、MCP 与工具**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 共享边界 | 同一个后端按解析后的 cwd 归组。多个终端可以看到同一工作区的会话列表、历史、审批、语言服务和 MCP 状态。启动新聊天不会自动隔离底层工作目录。 | [sessions](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/docs/advanced/01-sessions.md) |
| 生命周期 | 最先创建工作区的客户端决定进程级标志。查看连接数与忙碌状态可以判断是否还有其他人使用。事件流断开后工作区有自己的过期生命周期。 | [sessions](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/docs/advanced/01-sessions.md) |
| 上下文 | 项目初始化生成或整理项目指令。语言服务提供符号和诊断，技能携带专项操作说明。对话长短、语言服务索引和文件指令分别管理。 | [initialization](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/docs/advanced/02-initialization.md) · [lsps](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/docs/integrations/02-lsps.md) · [skills](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/docs/integrations/03-skills.md) |
| 工具与权限 | 可隐藏工具、将特定工具设为无需确认，或在会话内允许某类请求。共享工作区的待决队列要防止两个前端反复回答同一请求。 | [permissions](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/docs/configuration/03-permissions.md) |
| 扩展与通知 | MCP 引入外部工具，Channels 让外部来源把消息带进活动会话。外部事件到来与模型真正开始消费之间仍有运行状态差异。 | [mcps](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/docs/integrations/01-mcps.md) · [channels](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/docs/integrations/04-channels.md) |

### 运行路径与状态归属

Go 后端协调 Agent、会话服务和数据库。权限服务排队并记录决定，LSP 客户端维护进程连接。共用后端可以复用昂贵的工具连接，代价是工作区的配置和审批也会影响同一目录下的其他客户端。

**源码入口**　[Agent循环](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/internal/agent/agent.go) · [权限队列](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/internal/permission/permission.go) · [会话服务](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/internal/session/session.go) · [LSP连接](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/internal/lsp/client.go) · [数据库](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/internal/db/db.go) · [后端调用](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/internal/backend/backend.go)

## 工具可见、默认放行与会话许可

用户能让特定工具无需询问，也可以完全隐藏工具。只读 shell 快捷放行要求整条命令满足条件，文档明确指出重定向、管道等会使请求回到常规判断。

权限服务先看具体命令或工具是否在允许集合中，还能按请求键找会话授权。等待逻辑支持按作用域串行处理。自动批准会话、一次答复和长期配置由不同状态表示。

**Loom 验收建议**　把两个会话的同名请求同时送到宿主。一个会话内的选择只影响承诺范围，切换到另一会话时仍能看到自己的待决请求。

文档与实现　[03-permissions.md L28](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/docs/configuration/03-permissions.md#L28) · [permission.go L314](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/internal/permission/permission.go#L314) · [permission.go L435](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/internal/permission/permission.go#L435)

[检索该产品的文档](../sources.html#h16) · [官方入口](https://crush.charm.land) · [官网原始索引](https://crush.charm.land/llms.txt) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | Go 单二进制 |
| HU2 核心架构 | 默认本地模式（TUI、Agent、LSP、MCP、会话库同在一个进程）；设 `CRUSH_CLIENT_SERVER` 后由后台 `crush server` 运行 Agent，TUI 经 HTTP 连接。[server/index.md](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/docs/server/index.md) |
| HU3 模型层 | 多 provider、本地模型；provider 目录可在线更新；Bash 插件可加 provider |
| HU4 工具执行与隔离 | 本机执行，权限规则 |
| HU5 会话存储 | 会话数据库 |
| HU6 前端形态 | TUI |
| HU7 对外接入 | HTTP API：workspaces、events、prompts、宿主集成端点；`crush run` 非交互 |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1–HB3 | 文件、Shell、检索 | ✓ | — |
| HB4 | 权限与审批档位 | ✓ | allow、deny、safe、block、unblock；只读 Bash 防护；`--yolo` |
| HB5 | 会话续接与历史 | ✓ | — |
| HB6 | 上下文压缩 | ？ | — |
| HB7 | 多模型 | ✓ | — |
| HB8 | 项目指令文件 | ✓ | initialization、global context |
| HB9 | 非交互模式 | ✓ | — |
| HB10 | MCP 客户端 | ✓ | — |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA06 | LSP | 诊断等信息提供给 Agent | — |
| HA43 | **共享工作区** | 多个客户端按解析后的 `--cwd` 归入同一工作区，共享会话列表、消息、审批队列、LSP 与 MCP 状态 | 可借鉴：Loom App 与 CLI 共用会话已类似 |
| — | **宿主集成端点** | 编辑器把主题、当前文件和光标、备注交给 Crush；备注随下一条提示送达，不触发运行、不进聊天记录。[05-host-applications.md](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/docs/server/api/05-host-applications.md) | 可借鉴 |
| — | **Channels（实验）** | MCP 服务主动推事件进会话（webhook、CI 失败、聊天消息），协议采用 Claude Channels | — |
| HA16 | Hooks | 输入输出格式、执行方式有独立文档 | — |
| HA17、HA18、HA20 | 技能、命令、Bash 插件 | 插件是 Bash 脚本，可从 GitHub 安装，有信任控制 | — |
| HA39 | 指标 | metrics | — |
| — | 署名 | 提交带 Crush 署名（可配置） | — |

## 值得参考的实现

- **「下一条提示附带的备注」**：宿主补充上下文而不打断 Agent，可用于 Loom 把选中文本或文件交给下一回合。

## 不宜照搬

- FSL 许可证在两年内限制竞争性商用，Loom 不应复制其代码。
- 未见 ACP；接入只能走 HTTP API 或 `crush run`。
