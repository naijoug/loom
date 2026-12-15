# Happy

[slopus/happy](https://github.com/slopus/happy) @ [`104ff1e`](https://github.com/slopus/happy/tree/104ff1e33f29883853076e8ec6a2077bf186b664)（2026-12-10）· 25.0k ★ · TypeScript CLI 与中继服务；原生 iOS（Swift / UIKit）与 Android（Kotlin / Compose）· MIT

> **初查记录（2026-12-10）**　按固定提交通过 GitHub API 读取。本仓库是移动端、原始 CLI 和中继服务；桌面端（happy-desktop）和新的 Agent 运行时（happy-agent）在别的仓库，未调研。

## 定位

「离开电脑也能继续」：`happy claude` / `happy codex` 在终端包装原生 CLI，同一会话同步到手机端；设备间传输端到端加密。新版本强调多模型（Claude、Codex、Grok、Gemini、OpenCode、ACP Agent）、复用已有订阅、多人同时观看与操控同一会话。

## 功能全景与技术架构

**手机或电脑 → 同步与点对点请求 → 机器 daemon → 会话进程**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 设备与会话 | 移动端配对开发机，浏览同一账号下的机器与会话，进入已启动任务或要求机器端拉起新任务。机器在线与某个会话进程在线要分别判断。 | [cli-architecture](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/cli-architecture.md) · [realtime-sync-and-rpc](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/realtime-sync-and-rpc.md) |
| 本地和远程交替 | CLI 包装原生 Agent，本机继续使用熟悉的终端。手机查看输出、输入内容、答复审批或接手控制。针对不同 Agent，续接和分叉依赖各自的原生能力。 | [cli-architecture](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/cli-architecture.md) · [session-protocol](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/session-protocol.md) |
| 事件流 | 新会话以统一事件流表示文本、工具和子任务，旧记录仍有不同格式。历史补齐与实时更新都要维护事件顺序和关联，避免重新打开后重复显示一项操作。 | [session-protocol](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/session-protocol.md) · [realtime-sync-and-rpc](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/realtime-sync-and-rpc.md) |
| 附件与隐私 | 客户端负责内容加解密，数据密钥也有封装机制。上传的资产由独立对象存储承载，不能把内容加密外推为服务端完全没有路由元数据。 | [encryption](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/encryption.md) · [realtime-sync-and-rpc](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/realtime-sync-and-rpc.md) |
| 语音和协作 | 语音有独立链路，和手动消息共同作用在任务上下文上。多人观看与操作时，过期请求仍须按原会话和请求 ID 处理。 | [voice-architecture](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/voice-architecture.md) · [multi-process](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/multi-process.md) |

### 运行路径与状态归属

Socket.IO 更新端点区分账号、机器和会话三类连接。机器连接处理启动等控制命令，会话连接负责当次运行，账号连接接收跨会话变化。持久同步用于恢复，RPC 要求目标可达。多副本部署还要处理跨节点路由和临时掉线。

**源码入口**　[会话接口](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/api/apiSession.ts) · [加密封装](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/api/encryption.ts) · [CLI启动](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/claude/runClaude.ts) · [事件映射](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/codex/utils/sessionProtocolMapper.ts) · [iOS配对](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-ios/Sources/HappyCore/AgentConnection/PairingService.swift) · [旧版同步](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-ios/Sources/HappyCore/Sync/LegacySyncEngine.swift) · [服务端连接](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-server/sources/app/api/socket.ts)

## 手机选的权限在 CLI 如何落地

远端用户看到的是跨 Agent 的统一选项。以 Claude 为例，`read-only` 与 `safe-yolo` 在此转换函数都映射为 default，yolo 映射为 `bypassPermissions`。未指定模式时会保留 `undefined`，让 SDK 继续读取自己的配置。

模式转换和单次请求分开。通用处理器以请求 ID 保存待决回调，回复到达时先查表。另一个细节是权限说明列出的 Claude 模式漏了 auto，固定版本的映射函数明确透传它。不能单凭选项名推断进程获得的文件权限。

**Loom 验收建议**　切换 Agent 后在发送前列出实际模式。让手机和桌面先后答同一张卡，后到的答复应提示已经处理。

文档与实现　[permission-resolution.md L9](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/permission-resolution.md#L9) · [types.ts L41](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/api/types.ts#L41) · [permissionMode.ts L23](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/claude/utils/permissionMode.ts#L23) · [BasePermissionHandler.ts L79](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/utils/BasePermissionHandler.ts#L79)

[检索该产品的文档](../sources.html#a06) · [官方入口](https://happy.engineering) · [官网原始索引](https://happy.engineering/sitemap.xml) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | 原生 iOS、Android；终端 CLI |
| U2 后台 | `happy` CLI 包装进程 + 云端加密中继 |
| U3 与本机 Agent 的通信 | Claude：在终端时是原生界面，手机接管时改用 SDK 驱动；Codex：app-server |
| U4 / U5 状态与审批 | 协议事件；审批推送到手机 |
| U6 客户端与后台 | 端到端加密中继 |
| U7 存储 | 中继只存密文 |

相关功能：

- **包装原生 CLI**（U3）：`happy claude`、`happy codex`，终端体验不变。对 Loom：部分已有（终端页托管 Agent）。

### 实现细节

- `packages/happy-cli`：包装 Claude Code 与 Codex。Claude 会话在 **local 和 remote 两种模式间循环切换**：local 时用户直接在终端交互（原生 TUI）；手机端发来消息时切到 remote，通过 SDK 以程序方式驱动 Claude；用户回到终端按键时再切回 local，同一个 Claude 会话继续。[claude/loop.ts#L78-L115](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/claude/loop.ts#L78-L115)
- 统一类型有 8 种可选值，Claude 转换函数保留其中 5 种。详见上方模式映射与类型定义。
- **加密**：tweetnacl（libsodium 兼容）box 加密；中继服务只存密文。[api/encryption.ts](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/api/encryption.ts)
- `happy-server`（Prisma）与 `happy-server-rs`（Rust 重写）做加密同步中继；`happy-push-server` 是 Cloudflare Worker，通过 APNs / FCM 推送。
- 测试夹具覆盖 Claude 会话 JSONL 的边界情况：重复的 assistant 回复、被中断取消的权限请求、SDK 与非 SDK 任务、限流错误、goal 状态（active / cleared / completed）。

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ | — | — |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | — | — |
| B4 | 工具审批与权限档位 | ✓ | — | — |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ✓ | **多模型、子 Agent 委派**：每个任务选合适的模型 | 部分已有 |
| B8 | 内置终端 | 部分（包装） | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A07 | **Codex 线程分叉**（A07 分叉、编辑早先消息） | [codexThreadFork.ts](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/codex/codexThreadFork.ts) | A07：001、005、007、008、011、012、018 | 可借鉴 |
| A22 | **本地 ↔ 远程模式切换**（A22 终端界面与结构化聊天切换） | 同一会话在原生 TUI 与程序驱动之间来回 | A22：008、011 | 可借鉴：Loom 终端页与 Chat 共享会话 |
| A23 | **Claude goal 状态**（A23 会话目标与自动继续） | 从会话 JSONL 读取 goal 状态 | A23：013 | 可借鉴 |
| A33、A13 | **手机端**（A33 远程、Web、手机访问；A13 通知与注意力分级） | 查看会话、发消息、审批、推送 | A33：001、003、004、005、007、008、010、011、012、013、014、015、017；A13：004、005、008、011、012、013、019 | 不适用（当前） |
| A33 | **端到端加密同步**（A33 远程、Web、手机访问） | 中继只见密文 | A33：001、003、004、005、007、008、010、011、012、013、014、015、017 | 不适用（当前）；如做远程访问必须如此 |
| A35 | **多人会话**（A35 多人协作） | 邀请他人观看和操控 | A35：001、014 | 不适用 |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 复用订阅 | 使用已登录的 Claude / Codex 账号 | 已有（Loom 调用本机 CLI） |

## 值得参考的实现

- **local / remote 循环**：用一个状态机在「人直接用终端」和「程序驱动」之间切换，避免同一会话两个控制者同时在线。Agent Orchestrator 的 TUI ↔ Chat 交接是同一思路。
- **JSONL 边界夹具**：Loom 的 Claude stream-json 解析可以对照这些夹具补测试（重复回复、权限请求被中断）。

## 不宜照搬

- 依赖云中继与推送服务；Loom 目前只做本机。
