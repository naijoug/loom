# 路线图：从 ADE 调研中选取的原生功能

2026-12-10 · 草案，尚未实施。

依据：

- [ADE 功能报告](../../research/ade-feature-report.md) 与 [19 篇源码笔记](../../research/ade/)。
- 目录重整（`2988df6`）后的代码和 [docs/architecture](../../architecture/README.md)。

选取标准：能用 Swift / SwiftUI 原生实现，并符合「本机优先、启动参数注入、不改用户全局配置」的原则。功能编码（A01 等）与功能报告一致。

修订记录：

- **初稿**：六个阶段。
- **按目录重整修订**：
  - 路径改为 `src/Core`、`src/macOS`。
  - 计划索引链接改为 [plans/README.md](../README.md)。
  - daemon 接口改为引用架构文档的方法一览。
  - 纳入 [iOS 规划](../../architecture/ios.md)：新增「协议层」和「iOS 客户端」两个阶段，远程 / 手机访问不再列为不做。

## 1. 目标

- 补上同类产品普遍具备、而 Loom 没有的能力。按普及度和对用户的价值，依次是：
  - 注意力提醒。
  - 每回合改动与回退。
  - worktree 隔离。
  - 回合控制。
- 为 iOS 端铺路：新状态都在 `loomd` 中计算，经协议暴露，Mac App、`loom` CLI 和将来的 iOS App 共用。
- 界面用 SwiftUI 与 AppKit 原生实现，不引入 WebView。
- 每项都可以单独发布。

不在范围内：内置浏览器、IM 渠道、MCP 管理（Chat 有意禁用 MCP）、多 Agent 编排与团队、插件系统、云端服务和内置公网中继。理由见第 12 节。

## 2. 设计约束

以下约束来自架构文档，每项都要遵守：

- **状态只在 `loomd`**：App 和 CLI 不打开数据库，所有状态经 `DaemonClient` 读取（[架构总览](../../architecture/README.md)）。像「需要我」、用量、检查点、排队这类派生状态，都在 LoomCore 中计算后经协议返回，不放在 App 里。只有这样，CLI 和 iOS 才能拿到同样的结果。
- **协议类型面向 `LoomProtocol`**：新方法的参数和结果定义成 `Codable` 公开类型，不只是 `[String: String]`。这样第 4 节抽出协议层时可以直接搬走（[iOS 规划](../../architecture/ios.md)第 1 步）。
- **写操作带 `request` 编号**：沿用 `receipts` 幂等机制，重试不重复执行（[运行时](../../architecture/runtime.md#本机协议)）。
- **新能力进握手**：新增的方法组在 `hello` 的能力列表中声明，例如 `git`、`queue`。旧版 `loomd` 缺少某个能力时，客户端隐藏对应入口，而不是报错。
- **数据库**：新表按 `migrateResearchRequests` 的写法检测，然后在事务中创建，不改动已有表的结构。数据放在资料目录（`runtime-v2/`）下，不放进用户仓库（[数据](../../architecture/data.md)）。
- **文档同步**：增加方法、表或页面时，同步更新 `docs/architecture/` 中对应的页面。
- **App 新文件**：XcodeGen 按 `src/macOS/App` 目录收集源码；加文件后在 `src/macOS` 运行 `xcodegen generate`。

## 3. 当前状态（已核实）

| 方面 | 现状 | 位置 |
|---|---|---|
| 目录 | 共享引擎在 `src/Core/LoomCore`，App、`loomd`、CLI、UI 测试在 `src/macOS`，假 Agent 在 `src/TestSupport/Fixtures`；单元测试在 `src/Core/Tests`（6 个文件） | [架构总览](../../architecture/README.md#目录) |
| daemon 接口 | 会话、回合、运行、审批、Research、Agent 设置、终端、诊断八组方法；握手能力为 `subscribe,approve,stop,terminal,acp`；没有 git、用量、搜索、导入、排队相关的方法 | [方法一览](../../architecture/runtime.md#方法一览)、`src/Core/LoomCore/DaemonHost.swift:295` |
| 事件流 | 事件先写入 `events`，触发器生成带序号的 `journal`，客户端用 `run.subscribe` 按游标拉取；App 每 0.5 秒轮询 `revision` | [数据](../../architecture/data.md)、[macOS 客户端](../../architecture/macos-app.md) |
| 数据库 | 有 `projects`、`conversations`（含 `native`）、`turns`、`events`、`journal`、`receipts`、`approvals`、`citations`、Agent 与终端相关表；没有用量、检查点、worktree、审批规则、全文索引 | `src/Core/LoomCore/Store.swift:138-184` |
| 事件类型 | `assistant`、`reasoning`、`tool`、`plan`、`status`、`runtime`、`error`；没有 `usage` | `src/Core/LoomCore/Adapters.swift` |
| Codex 适配 | app-server，只用了 `thread/start`、`thread/resume`、`turn/start`、`turn/interrupt` 和两种审批请求 | `Adapters.swift` |
| Claude 适配 | 双向 stream-json，Ask 档用 `--permission-prompt-tool stdio`，读取 `result` 事件 | `Adapters.swift:444-467` |
| 运行中输入 | 运行时输入框只有停止按钮 | `src/macOS/App/Composer.swift:10,26` |
| 通知 / 菜单栏 / 角标 | 没有：`src/` 中没有 `UNUserNotificationCenter`、`MenuBarExtra`、`dockTile` | — |
| git | LoomCore 与 App 都不调用 git | — |
| diff 渲染 | 回答中的 diff 代码块已有着色组件 | `src/macOS/App/AnswerText.swift:601,651` |
| 进程回收与重启 | 空闲 Agent 进程 300 秒后回收，最多 12 个；`loomd` 异常退出后，遗留的运行中回合标为 interrupted，下一回合原生续接 | `src/Core/LoomCore/Runtime.swift:47,82`、`DaemonHost.swift`（`recoverIfAbandoned`） |
| 跨平台 | `LoomCore` 依赖 `LoomSystem`、SwiftTerm、`ServiceManagement`、`Process`，只能为 macOS 编译；还没有 `LoomProtocol` | [iOS 规划](../../architecture/ios.md#现状的限制) |
| 平台 | macOS 14，swift-tools 5.9 | `Package.swift` |

本机 CLI 协议实测（2026-12-10，未发送回合）：

- **Codex 0.175.0**：`codex app-server generate-json-schema` 列出了以下方法：
  - 回合与线程：`turn/steer`、`thread/fork`、`thread/revert`、`thread/list`、`thread/read`、`turn/diff/updated`、`thread/goal/*`。
  - 用量：`thread/tokenUsage/updated`（字段 `inputTokens`、`cachedInputTokens`、`outputTokens`、`reasoningOutputTokens`、`totalTokens` 等）、`account/rateLimits/read`。
  - 审批决定包含 `acceptForSession`。
- **Claude Code 2.1.340**：`--help` 列出 `--fork-session`、`--session-id`、`--replay-user-messages`。`--resume-session-at` 不在帮助中（vibe-kanban 在用），视为隐藏参数，使用前要实测。

## 4. 阶段一：注意力与用量（小，先做）

不依赖其他阶段，改动集中，用户每天都用得到。这里计算出的状态，iOS 端以后会直接复用。

### 1.1 「需要我」状态（A16）

- **结果**：`conversation.list` 为每个对话返回注意力状态和待审批数。状态依次为：待审批、失败、运行中、完成未读、空闲。
- **实现**：在 LoomCore 中由 `turns.status` 和 `approvals` 中未决的记录推导，不另外落库（参考 Agent Orchestrator「只存事实、读时推导」）。「完成未读」需要记录已读位置，新表 `reads(conversation, turn)`，由客户端用 `conversation.read` 标记。
- **验证**：`StoreTests` 覆盖各种状态组合。

### 1.2 系统通知与 Dock 角标（A13）

- **结果**：
  - 回合完成、失败，或等待审批时，发送系统通知。
  - Dock 角标显示待审批数。
  - 点击通知跳到对应对话。
- **实现**：
  - App 在 `revision` 变化后比较 1.1 的状态，用 `UNUserNotificationCenter` 发通知，用 `NSApp.dockTile.badgeLabel` 显示角标。
  - 设置页加三个开关，默认只开审批。
  - App 未运行时不发通知，这一点写进设置说明。
- **位置**：新建 `src/macOS/App/Attention.swift`；`Workspace.swift`；`SettingsPage.swift`。
- **验证**：单元测试覆盖状态变化到通知的映射；在真实回合中触发一次审批并截图。

### 1.3 侧栏排序与菜单栏（A16）

- **结果**：侧栏按 1.1 的状态排序并显示状态点。可选的 `MenuBarExtra` 列出运行中和待审批的回合，可以在菜单里直接允许或拒绝。
- **实现**：只改 `src/macOS/App/WorkspaceView.swift`；菜单栏复用 `Workspace.answer(_:allow:)`。
- **参考**：Morph Code、Open Island。
- **验证**：UI 测试覆盖排序；从菜单栏手动审批一次。

### 1.4 每回合用量与耗时（A14）

- **结果**：回合页脚显示输入、缓存、输出 token 和耗时，Claude 另显示费用；对话头部显示累计值。设置页可选显示 Codex 额度。
- **实现**：
  - 新增 `usage` 事件，值为 JSON，不改表结构。
  - Codex 处理 `thread/tokenUsage/updated`；Claude 从 `result` 事件读取。
  - 字段名以一次真实回合的日志为准，这是本项的第一步验收。
  - OpenCode 和 ACP 能拿到就记录，拿不到就不显示。
- **位置**：`src/Core/LoomCore/Adapters.swift`、`OpenCode.swift`、`ACP.swift`；`src/macOS/App/ConversationView.swift`。
- **验证**：用录制的协议片段做解析测试；Codex、Claude 各跑一次真实回合。

### 1.5 错误归类（A15）

- **结果**：登录失效、额度用尽、密钥错误、网络、CLI 版本过旧这几类错误，显示专门的说明和处理按钮，例如「打开终端登录」「运行诊断」。
- **实现**：
  - LoomCore 新增 `ErrorKind`，输入为 `error` 事件和退出码，规则按 Agent 分别写，与 `agent.doctor` 联动。
  - stderr 原文不落盘（[运行时](../../architecture/runtime.md#一次回合)），所以分类在读取 stderr 时完成，只保存分类结果。
- **参考**：Warp、CloudCLI。
- **验证**：表驱动单元测试。

## 5. 阶段二：抽出协议层（中，结构调整）

即 [iOS 规划](../../architecture/ios.md#分步) 的第 1、2 步。

把它放在第二阶段，是因为后面的阶段会加入很多新类型，先有协议层，这些类型可以直接放进去，省掉以后搬迁。这一阶段不改变任何行为。

- **结果**：
  - 新增 SwiftPM target `LoomProtocol`（`src/Core/LoomProtocol`），平台声明 macOS 14 和 iOS 17。
  - 公开数据类型和 JSON-RPC 编解码移入其中，包括 `Project`、`Conversation`、`Turn`、`RunEvent`、`SequencedEvent`、`PermissionRequest`、`TerminalInfo`，以及阶段一新增的注意力和用量类型。
  - `LoomCore` 重新导出 `LoomProtocol`，macOS 端的代码不用改。
  - `DaemonClient` 的连接改为接口，目前只有 Unix socket 一个实现。
- **位置**：`Package.swift`、`src/Core/LoomCore/DaemonWire.swift`、`DaemonClient.swift`；更新 `docs/architecture/README.md` 的分层图。
- **验证**：
  - 现有测试全部通过。
  - 增加一个只依赖 `LoomProtocol` 的编解码测试。
  - 执行 `xcodebuild -scheme LoomProtocol -destination 'generic/platform=iOS' build`（或等价命令），确认能为 iOS 编译。
- **风险**：类型的公开范围变大。只移客户端需要的类型，`Store` 的内部类型留在 LoomCore。

## 6. 阶段三：每回合改动与回退（中，核心缺口）

依赖关系为 3.1 → 3.2 → 3.3。

### 3.1 Git 模块

- **结果**：新建 `src/Core/LoomCore/Git.swift`，调用 `/usr/bin/git`，提供以下函数：仓库检测、`status`、`diff`、写树、读树。不引入 libgit2。
- **实现**：复用 `ShellEnvironment` 和现有的进程封装。项目不是 git 仓库时，后续入口全部隐藏。握手能力加入 `git`。
- **验证**：测试中在临时目录 `git init`，覆盖各个函数。

### 3.2 每回合检查点（A08）

- **结果**：每个可写回合开始和结束时各做一次快照；可以按回合列出改动的文件，并「撤销本回合」。
- **实现**：
  - 照 Morph Code 的做法：快照存在 `runtime-v2/checkpoints/<project>/` 下的私有对象库，通过 `GIT_INDEX_FILE`、`GIT_OBJECT_DIRECTORY` 和 alternates 读取用户仓库，不写用户仓库的 index、objects 和 refs。
  - 跳过大的未跟踪文件和依赖目录，每个项目只保留最近 N 个回合。
  - 快照记为 `checkpoint` 事件（前后两个 tree ID）。
  - 新增方法 `turn.changes`、`turn.revert`（带 `request`）。
  - 撤销前，若工作区在回合结束后又有改动，先提示确认。
- **位置**：`Git.swift`、`Service.swift`（回合开始与结束）、`DaemonHost.swift`；更新 `docs/architecture/runtime.md` 与 `data.md`。
- **验证**：在临时仓库中跑完整流程（快照、改动、撤销），并断言用户仓库 `.git` 的内容没有变化。

### 3.3 改动视图与行评论回送（A02）

- **结果**：
  - 回合卡片上显示「N 个文件改动」。
  - 点开后，左边是文件列表，右边是按 hunk 排列的 diff。
  - 可以选中几行写评论，所有评论汇成一条消息，作为下一条消息发给 Agent。
- **实现**：
  - 把 `AnswerText` 的 diff 组件拆成独立视图，新建 `src/macOS/App/ChangesView.swift`。
  - 评论只存在 App 状态中，发送时拼成「文件:行 + 原文 + 评论」的格式。
  - Codex 的 `turn/diff/updated` 只作实时预览，最终以检查点为准。
- **参考**：Vibe Kanban、Paradev、Plannotator。
- **验证**：UI 测试覆盖选中行、写评论、发送；截图放 `.designs/turn-changes/`。

## 7. 阶段四：worktree 会话（中）

> 2026-12-23 已实现（`de38d35`）。与下面的草案不同：一个 worktree 登记为一个项目，默认放在 `~/.loom/worktrees/`，不做 setup 命令；忽略文件用 `.worktreeinclude` 复制。推送和开 PR 未做。现状见[运行时文档](../../architecture/runtime.md#worktree)。

依赖 3.1。

- **结果**：
  - 新建对话时选择「当前工作树」或「隔离 worktree」。
  - 隔离模式从当前 HEAD 新建分支和 worktree，并记录 base commit。
  - 对话页显示分支和相对 base 的改动。
  - 「归档 worktree」释放目录、保留分支，需要时再重建。
- **实现**：
  - 新表 `worktrees(conversation, path, branch, base)`。
  - worktree 放在 `runtime-v2/worktrees/`，不放进用户仓库。
  - 按项目设置可选的 setup 命令和 `.env` 复制。
  - 提交、推送、开 PR 只提供按钮，每次都需用户确认。
  - 这里的目录与现有的 `workspaces/<conversation>`（无项目 Research 用）并列，命名上要区分清楚。
- **参考**：Claude Squad 的生命周期，ThinkRail 的「沉降」，HumanLayer 的 setup。
- **验证**：在临时仓库中覆盖新建、归档、恢复；真实回合确认 Agent 的工作目录是 worktree。

## 8. 阶段五：回合控制（中）

各项相互独立。每个适配器声明自己支持哪些控制，界面和 CLI 按声明显示入口。

| 功能 | Codex（已在 schema 中确认） | Claude | 其他 Agent |
|---|---|---|---|
| 5.1 运行中排队（A06） | `loomd` 队列，回合结束后发送 | 同左 | 同左 |
| 5.2 回合中引导 steer（A06） | `turn/steer` | stdin 已打开，回合中写入用户消息，语义需实测 | 退化为排队 |
| 5.3 分叉对话（A07） | `thread/fork` | `--resume <id> --fork-session` | 隐藏入口 |
| 5.4 编辑早先消息（A07 + A08） | `thread/fork` 到指定回合或 `thread/revert`（参数需实测）；文件用检查点回退 | `--resume-session-at`（隐藏参数，需实测）；文件用检查点回退 | 隐藏入口 |
| 5.5 侧问（A09） | `thread/fork` 建只读分支，回答不写回父对话 | `--fork-session` 加 `read` 档 | 隐藏入口 |

- **实现**：
  - `Agent` 增加能力集合，与 `Agent.supports(_:)` 并列。
  - 排队记为 `queued` 事件，`loomd` 重启后可见，但不会自动发送。
  - `Composer.swift` 在运行时同时显示「排队」「引导」和停止按钮。
  - 侧问用 `AccessMode.read`，界面是附在对话旁的面板（参考 Morph Code Side Chat）。
  - 新方法 `run.queue`、`run.steer`、`conversation.fork`；握手能力加入 `queue`、`steer`、`fork`。
- **验证**：每项都有基于录制片段的协议级测试；5.2、5.4 先用真实回合确认语义，再开放入口。
- **依赖**：5.4 的文件回退依赖 3.2。

## 9. 阶段六：审批规则与会话资料（中）

### 6.1 「本对话始终允许同类操作」（A11）

- **结果**：审批卡片增加「本对话始终允许」，匹配同一工具，命令类按前缀匹配。规则在对话设置中可见、可删除。现有的拒绝规则（如读取 `.env`）仍然优先。
- **实现**：
  - Codex 直接回 `acceptForSession`。
  - Claude 和 ACP 由 `PermissionBroker` 按规则代答，并记一条 `runtime` 事件，做法与 Full 档代答一致。
  - 新表 `permit_rules(conversation, tool, prefix)`。
- **参考**：AionUi、HumanLayer、Morph Code。
- **验证**：在 `PermissionTests` 中测试规则匹配；真实回合中，同类命令第二次不再询问。

### 6.2 导入原生会话（A17）

- **结果**：在项目中列出 Loom 之外创建的 Claude Code、Codex 会话，选中后导入为 Loom 对话，之后可以原生续聊。
- **实现**：
  - Codex 用 `thread/list`、`thread/read`。
  - Claude 只读解析 `~/.claude/projects/<编码后的路径>/*.jsonl`，不修改原文件。
  - 导入时写入 `turns`，并在 `conversations.native` 中记录原生 ID。
- **参考**：opcode、CloudCLI、Morph Code。
- **验证**：用 `src/TestSupport/Fixtures` 下的夹具做解析测试；导入后续聊一次真实回合。

### 6.3 全局搜索（A18）

- **结果**：⌘K 面板搜索所有对话的问题和回答，显示片段预览。
- **实现**：用 SQLite FTS5 虚拟表索引 `turns`，由触发器同步，写法照 `journal`；新方法 `search`。
- **验证**：迁移测试（已有数据库建立索引）和查询测试。

## 10. 阶段七：iOS 客户端（大）

即 [iOS 规划](../../architecture/ios.md#分步) 的第 3–5 步。依赖阶段二；阶段一和阶段六的状态与方法可以直接复用。

- **7.1 `loomd` 远程监听**：
  - 默认关闭，在设置中开启后监听局域网，并用 Bonjour 广播。
  - 连接必须加密并配对。首次在 Mac 上显示配对码或二维码，iOS 保存设备凭据。
  - 按设备授予能力（只读、审批、发消息、终端），可以在 Mac 上撤销。
  - 握手和游标长轮询保持不变，适合移动网络断线重连。
- **7.2 iOS App**（`src/iOS`）：
  - 会话列表按 1.1 的注意力状态排序。
  - 可以阅读回合、发送消息、处理审批卡片，并显示 1.4 的用量。
  - 终端先只读。
- **7.3 局域网外访问**（可选）：经用户自己的网络（如 Tailscale）或自建中继，`loomd` 不内置公网服务。
- **需要先定**（同 iOS 规划）：
  - 加密与配对方式：TLS 加证书固定，或基于配对码的 Noise / PAKE。
  - iOS 上是否允许「全部授权」。
  - 审批推送需要 APNs 和服务端组件；不做推送时，只在 App 打开时拉取。
- **参考**：Happy（端到端加密、手机审批）、T3 Code（局域网或 Tailscale）、Agent Orchestrator（移动端推送审批）。
- **验证**：
  - 配对与撤销做集成测试。
  - 在模拟器上连接本机 `loomd`，完成读取、发送、审批。
  - 断网后重连不丢事件。

## 11. 阶段八：daemon 升级不中断（大，最后做）

- **结果**：升级或重启 `loomd` 时，进行中的 Chat 回合和终端都不中断。目前重启会结束终端，回合会被标为 interrupted（[数据](../../architecture/data.md#不落盘的内容)）。
- **方案**：
  - 每个运行中的 Agent 进程由独立的会话 host 持有（同一可执行文件的子命令）。`loomd` 通过用户私有 Unix socket 重连它，并重放未读事件（参考 Agent Orchestrator ADR 0003，改用 Unix socket）。
  - 终端的 PTY master fd 通过 `SCM_RIGHTS` 交给新 `loomd`（参考 Paradev）。`LoomSystem` 中已有 socket 的 C 封装，可以在其中扩展。
  - 无法接续时沿用现有做法。可选增加自动续跑，但要有次数上限和明确提示。
- **风险**：进程归属、孤儿清理、协议版本兼容。开始前单独写设计文档并评审。
- **验证**：在回合进行时重启 `loomd`，断言事件不丢、进程不重复。

## 12. 不做与暂缓

| 功能 | 原因 |
|---|---|
| 内置公网服务或托管中继 | 违反本机优先；局域网外访问只走用户自己的网络（阶段七） |
| 内置浏览器（A36） | 需要 WebView |
| MCP、技能管理（A29） | Chat 有意禁用 MCP |
| 多 Agent 编排、团队、Agent 间消息（A25、A26） | 先把单会话体验做完整 |
| 会话目标与自动继续（A23） | Codex 已有 `thread/goal/*`，可在阶段五之后评估；需要预算和次数上限 |
| 多模型并跑（A27） | 依赖 worktree，价值待验证；阶段四之后再评估 |
| 写入用户全局 hook 配置、截屏识别审批、无审批时默认跳过权限 | 见调研中的「不宜照搬」 |

## 13. 建议顺序与工作量

| 顺序 | 项 | 依赖 | 工作量 |
|---|---|---|---|
| 1 | 1.1 「需要我」状态 | — | 小 |
| 2 | 1.2 通知与角标 | 1.1 | 小 |
| 3 | 1.4 用量与耗时 | — | 小 |
| 4 | 1.3 侧栏排序与菜单栏 | 1.1 | 小 |
| 5 | 1.5 错误归类 | — | 小 |
| 6 | 2 抽出协议层 | — | 中 |
| 7 | 3.1 Git 模块 | — | 小 |
| 8 | 3.2 检查点与撤销 | 3.1 | 中 |
| 9 | 3.3 改动视图与评论 | 3.2 | 中 |
| 10 | 5.1 排队 · 5.2 steer | — | 中 |
| 11 | 4 worktree 会话 | 3.1 | 中 |
| 12 | 5.3 分叉 · 5.5 侧问 | — | 中 |
| 13 | 6.1 始终允许规则 | — | 小 |
| 14 | 5.4 编辑早先消息 | 3.2、5.3 | 中 |
| 15 | 6.2 导入 · 6.3 搜索 | — | 中 |
| 16 | 7 iOS 客户端 | 2，配对方案 | 大 |
| 17 | 8 升级不中断 | 单独设计 | 大 |

如果手机端更急，阶段七可以提到第 9 项之前：只依赖阶段二，阶段一的状态让它一开始就有可用的列表和审批。

每一项的验收命令：

- `swift test`、`swift build`、`scripts/debug.sh build`。
- 涉及 App 时，再运行 `xcodegen generate` 和 UI 测试。
- 涉及 Agent 协议时，用真实 Agent 跑一个回合，并分别记录账号、网络或权限方面的限制。

每完成一项，在 `docs/plans/<日期>/` 下另写实施记录，在 [计划索引](../README.md) 中登记，并更新 `docs/architecture/`。

## 14. 待确认

- 通知的默认值：建议审批默认开，完成和失败默认关。
- 菜单栏图标是常驻，还是只在有运行中的回合时显示。
- 阶段七在顺序中的位置（第 13 节）。
- iOS 的配对与加密方案（第 10 节）。
