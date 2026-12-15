# PicoClaw

[sipeed/picoclaw](https://github.com/sipeed/picoclaw) @ [`bbf6893`](https://github.com/sipeed/picoclaw/tree/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6)（2026-12-10）· 30.2k ★ · Go · MIT

> **初查记录（2026-12-10）**　只读了 README（含 News）。

## 定位

矽速（Sipeed）的超轻量个人 AI 助手，受 nanobot 启发，用 Go 重写；README 称 95% 核心代码由 Agent 生成、人工复核。主打能在 10 美元的 RISC-V 板上运行：内存小于 10 MB，0.6 GHz 单核下 1 秒内启动，单二进制支持 RISC-V、ARM、MIPS、x86，并有 Android APK。[README.md](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/README.md)

## 功能全景与技术架构

**渠道适配 → 三层路由 → Agent 循环与临时子回合 → 观察事件**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 身份和模型 | 先选处理消息的 Agent，再决定用哪些维度隔离会话，最后选择主模型或轻量模型。来自相同平台的两条消息并不天然共享历史。 | [routing-system](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/docs/architecture/routing-system.md) · [session-system](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/docs/architecture/session-system.md) · [chat-apps](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/docs/guides/chat-apps.md) |
| 中途纠正 | 运行中可以在工具边界注入新要求。事件流单独供客户端观察 Agent、渠道和消息总线，观察事件并不赋予修改当前运行的权限。 | [runtime-events](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/docs/architecture/runtime-events.md) · [steering](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/docs/architecture/steering.md) |
| 子回合 | 工具可开启短命的独立上下文完成子任务。文档规定临时历史最多 50 条消息、最多三层嵌套，结束后不把中间消息直接堆回主线。 | [subturn](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/docs/architecture/subturn.md) |
| 主动运行 | Cron 在指定时间运行任务，心跳周期判断是否有值得打扰用户的新情况。上次活跃渠道仅是候选投递目标，内部渠道和无效地址需要过滤。 | [routing-system](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/docs/architecture/routing-system.md) · [chat-apps](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/docs/guides/chat-apps.md) |
| 学习 | 启用后在正常回合结束记录任务结果、使用的技能和工具。后台聚合同类成功记录达到阈值才准备技能草稿，写入前校验格式，心跳回合跳过。 | [agent-self-evolution](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/docs/architecture/agent-self-evolution.md) |

### 运行路径与状态归属

Go 的 Agent 循环消费渠道消息，Session Key 和上下文管理器分别控制历史归属与模型输入。工具、心跳、Cron 都有独立服务。长期技能改进走后处理，降低每次回复都重新整理历史的成本。

**源码入口**　[Agent循环](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/pkg/agent/agent.go) · [上下文](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/pkg/agent/context_manager.go) · [渠道管理](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/pkg/channels/manager.go) · [心跳](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/pkg/heartbeat/service.go) · [Cron](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/pkg/cron/service.go) · [会话键](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/pkg/session/key.go) · [Shell工具](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/pkg/tools/shell.go)

## 后台巡查结果要送到哪里

心跳按周期检查待办。服务定义默认 30 分钟和最小 5 分钟的间隔。无事时提示模型返回专用的 `HEARTBEAT_OK`，确实有事才需要用户关注。

发送路径读取最后活跃渠道，拆成平台与用户标识，过滤内部渠道、无效值和没有收件人的情况。执行检查与成功通知用户是两个可以独立失败的步骤。

**Loom 验收建议**　设备最近在另一个群中活跃时，不应顺手把项目结果送过去。创建任务时绑定收件范围，缺少目标时保留本机记录和待投递提示。

文档与实现　[README.md](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/README.md) · [service.go L27](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/pkg/heartbeat/service.go#L27) · [service.go L314](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/pkg/heartbeat/service.go#L314)

[检索该产品的文档](../sources.html#p10) · [官方入口](https://docs.picoclaw.io) · [官网原始索引](https://docs.picoclaw.io/sitemap.xml) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | WebUI Launcher（`localhost:18800`）、系统托盘（Windows、Linux）、Android APK、CLI |
| U2 常驻进程 | 单二进制 gateway，实验性热重载 |
| U3 Agent loop | 自研；v0.2.4 重构为 SubTurn、Hooks、Steering、EventBus |
| U4 模型 | 多 provider；按规则路由，简单问题交给轻量模型 |
| U7 存储与记忆 | `~/.picoclaw/config.json` 与工作区；JSONL 记忆存储 |

## 功能

| 编码 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|
| B5 | ✓ | [加载器](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/pkg/skills/loader.go)区分工作区、全局和内置技能，可列举、按名读取和生成摘要 | 参考 |
| B1–B4、B6–B8 | ✓ | `.security.yml`、敏感数据过滤、cron 安全门 | — |
| A13 | ✓ | Steering（v0.2.4） | 见 ADE A06 |
| A15 | ✓ | 子 Agent 与 `spawn_status` 状态查询 | 不适用 |
| A23 | ✓ | Android APK，不需要 Termux | 不适用 |
| A27 | ✓ | LicheeRV-Nano、NanoKVM、MaixCAM 等硬件 | 不适用 |
| A28 | ✓ | MCP；Web UI 管理 MCP 服务器；`picoclaw mcp add / test` | 参考 |
| A32 | ✓ | WebUI Launcher | 不适用 |

## 对 Loom

参考价值有限。可借鉴的只有 MCP CLI 的 `test` 子命令（添加前先测试连通），与 Loom「测试并添加 ACP Agent」的思路一致。

## 不宜照搬

- 「95% 由 Agent 生成」加快速合并，README 自己承认近期内存占用回升到 10–20 MB。
