# 路线图：从 ADE 调研中选取的原生功能

2026-12-10 · 草案，尚未实施。依据 [ADE 功能报告](../../research/ade-feature-report.md) 与 [19 篇源码笔记](../../research/ade/)，结合 Loom 当前代码，挑出能用 Swift / SwiftUI 原生实现、符合「本机优先、启动参数注入、不改用户全局配置」原则的功能，按依赖关系排成六个阶段。功能编码（A01 等）与功能报告一致。

## 1. 目标

- 补上同类产品普遍具备、而 Loom 没有的能力。按普及度和对 Loom 用户的价值排序，依次是：注意力提醒、每回合改动与回退、worktree 隔离、回合控制。
- 所有新能力放在 LoomCore 与 loomd 中，App 和 `loom` CLI 共用；界面全部用 SwiftUI 与 AppKit 原生实现，不引入 WebView。
- 每个阶段可以单独发布，并可用 `swift test`、`swift build`、`scripts/debug.sh build` 加一次真实 Agent 回合验收。

不在范围内：远程 / 手机访问、内置浏览器、IM 渠道、MCP 管理（Chat 禁用 MCP）、多 Agent 编排与团队、插件系统、云端服务。理由见第 9 节。

## 2. 当前状态（已核实）

| 方面 | 现状 | 位置 |
|---|---|---|
| daemon 接口 | 25 个方法（含 `run.start`）：会话、回合、审批（`permit.list` / `permit.answer`）、`run.subscribe`、`run.stop`、Agent 诊断等；没有 git、用量、搜索、导入相关接口 | `Sources/LoomCore/DaemonHost.swift` |
| 数据库 | `projects`、`conversations`（含 `native` 原生会话 ID）、`turns`、`events`、`approvals`、Agent 设置表、`citations`；没有用量、检查点、worktree 字段 | `Sources/LoomCore/Store.swift:138-184` |
| 事件类型 | `assistant`、`reasoning`、`tool`、`plan`、`status`、`runtime`、`error`；没有 `usage` | `Sources/LoomCore/Adapters.swift` 等 |
| Codex 适配 | app-server，只用了 `thread/start`、`thread/resume`、`turn/start`、`turn/interrupt` 和两种审批请求 | `Adapters.swift` |
| Claude 适配 | 双向 stream-json（`--input-format stream-json --include-partial-messages`），Ask 档用 `--permission-prompt-tool stdio`；读取 `result` 事件 | `Adapters.swift:444-467` |
| 运行中输入 | 运行时输入框只显示停止按钮，不能再发消息 | `App/Composer.swift:10,26` |
| 通知 / 菜单栏 / 角标 | 没有：代码中没有 `UNUserNotificationCenter`、`MenuBarExtra`、`dockTile` | — |
| git | LoomCore 与 App 都没有调用 git | — |
| diff 渲染 | 回答中的 diff 代码块已有着色组件，可以复用 | `App/AnswerText.swift:601,651` |
| 进程回收 | 空闲 Agent 进程 300 秒后回收，最多保留 12 个 | `Sources/LoomCore/Runtime.swift:47,82` |
| 重启 | loomd 重启时把未完成的运行标为 interrupted，下一回合原生续接 | `DaemonHost.swift`、`Service.swift` |
| 平台 | macOS 14，swift-tools 5.9 | `Package.swift` |

本机 CLI 协议实测（2026-12-10，未发送回合）：

- **Codex 0.175.0**：`codex app-server generate-json-schema` 列出 `turn/steer`、`thread/fork`、`thread/revert`、`thread/list`、`thread/read`、`thread/tokenUsage/updated`（字段 `inputTokens`、`cachedInputTokens`、`outputTokens`、`reasoningOutputTokens`、`totalTokens` 等）、`account/rateLimits/read`、`turn/diff/updated`、`thread/goal/*`，审批决定含 `acceptForSession`。
- **Claude Code 2.1.340**：`--help` 列出 `--fork-session`、`--session-id`、`--replay-user-messages`。`--resume-session-at` 不在帮助中（vibe-kanban 在用），视为隐藏参数，用之前要实测。

## 3. 阶段一：注意力与用量（小，先做）

不依赖其他阶段，改动集中，用户每天都会感受到。

### 1.1 系统通知与 Dock 角标（A13）

- **结果**：回合完成、失败、等待审批时发送系统通知；Loom 不在前台时，Dock 角标显示待审批数；点击通知跳到对应对话。
- **实现**：App 订阅现有 `run.subscribe` 状态变化，用 `UNUserNotificationCenter` 发送通知，用 `NSApp.dockTile.badgeLabel` 显示角标。设置页加三个开关：完成、失败、审批。cmux 的「否定句不算失败」只适用于终端文本；Chat 直接用回合状态，不需要文本分类。
- **位置**：新建 `App/Attention.swift`；`Workspace.swift`（状态来源）；`SettingsPage.swift`。
- **验证**：单元测试覆盖状态 → 通知的映射；在真实回合中手动触发审批并截图。

### 1.2 侧栏「需要我」排序与菜单栏（A16）

- **结果**：侧栏对话按待审批 → 失败 → 运行中 → 其余排序，并显示状态点；可选的 `MenuBarExtra` 列出运行中和待审批的回合，在菜单里直接允许或拒绝。
- **实现**：排序和状态点只改 `WorkspaceView.swift`；菜单栏用 SwiftUI `MenuBarExtra`（macOS 13+ 可用），复用 `Workspace.answer(_:allow:)`。
- **参考**：Agent Orchestrator 的看板分道；Morph Code、Open Island 的菜单栏与浮层审批。
- **验证**：UI 测试覆盖排序；从菜单栏手动审批一次。

### 1.3 每回合用量与耗时（A14）

- **结果**：每个回合的页脚显示输入、缓存、输出 token 和耗时，Claude 另显示费用；对话头部显示累计值。设置页可选显示 Codex 额度（`account/rateLimits/read`）。
- **实现**：新增 `usage` 事件类型，值为 JSON，不改表结构。Codex 处理 `thread/tokenUsage/updated` 通知；Claude 从 `result` 事件读取用量、耗时、费用。字段名以一次真实回合的日志为准，作为本阶段第一项验收。OpenCode 和 ACP 能拿到用量就记录，拿不到就不显示。
- **位置**：`Adapters.swift`、`OpenCode.swift`、`ACP.swift`；`App/ConversationView.swift`。
- **验证**：用录制的协议片段做解析测试；Codex、Claude 各跑一次真实回合。

### 1.4 错误归类（A15）

- **结果**：登录失效、额度用尽、密钥错误、网络、CLI 版本过旧这几类错误显示专门的说明和处理按钮（例如「打开终端登录」「运行诊断」），不再只显示原始 stderr。
- **实现**：在 LoomCore 中加 `ErrorKind` 分类器，输入为 `error` 事件和退出码，规则按 Agent 分别写；与现有 `agent.doctor` 联动。
- **参考**：Warp 的错误归类，CloudCLI 的认证状态。
- **验证**：表驱动单元测试覆盖已知错误文本。

## 4. 阶段二：每回合改动与回退（中，核心缺口）

依赖关系为 2.1 → 2.2 → 2.3。

### 2.1 LoomCore 的 Git 模块

- **结果**：LoomCore 内一组调用 `/usr/bin/git` 的小函数：仓库检测、`status`、`diff`、写树、读树。不引入 libgit2。
- **实现**：新建 `Sources/LoomCore/Git.swift`，复用现有的 `Process` 与登录环境（`ShellEnvironment.swift`）。项目不是 git 仓库时，后续功能全部隐藏。
- **验证**：测试中用临时目录 `git init`，覆盖各个函数。

### 2.2 每回合检查点（A08）

- **结果**：每个可写回合开始和结束时各做一次快照；可以按回合列出改动的文件，并「撤销本回合」。
- **实现**：照 Morph Code 的做法。快照存在 `LOOM_DATA_DIR/checkpoints/<project>/` 下的私有对象库，通过 `GIT_INDEX_FILE`、`GIT_OBJECT_DIRECTORY` 和 alternates 读取用户仓库，不写用户仓库的 index、objects 和 refs。跳过大的未跟踪文件和依赖目录，每个项目只保留最近 N 个回合。快照记为 `checkpoint` 事件（前后两个 tree ID）。撤销前若工作区在回合结束后又有改动，先提示确认。
- **位置**：`Git.swift`、`Service.swift`（回合开始与结束）、新增 daemon 方法 `turn.changes`、`turn.revert`。
- **验证**：测试中用临时仓库跑完整流程：快照、改动、撤销，并断言用户仓库的 `.git` 内容没有变化。

### 2.3 改动视图与行评论回送（A02）

- **结果**：回合卡片上显示「N 个文件改动」，点开后左边是文件列表、右边是按 hunk 排列的 diff；可以选中几行写评论，所有评论汇成一条消息，作为下一条消息发给 Agent。
- **实现**：diff 渲染复用 `AnswerText` 的 diff 组件并拆成独立视图；评论只存在 App 状态中，发送时拼成「文件:行 + 原文 + 评论」格式。Codex 的 `turn/diff/updated` 可以作为实时预览来源，但以检查点为准。
- **参考**：Vibe Kanban、Paradev、Plannotator 的评论回送。
- **验证**：UI 测试覆盖选中行、评论、发送；截图放 `.designs/turn-changes/`。

## 5. 阶段三：worktree 会话（中）

依赖 2.1。

- **结果**：新建对话时选择「当前工作树」或「隔离 worktree」。隔离模式从当前 HEAD 新建分支和 worktree，并记录 base commit；对话页显示分支和相对 base 的改动。对话可以「归档 worktree」：释放 worktree 目录、保留分支，需要时再重建。
- **实现**：新表 `worktrees(conversation, path, branch, base)`，按 `migrateResearchRequests` 的写法检测后在事务中建表，避免改动 `conversations` 的结构。worktree 放在 `LOOM_DATA_DIR/worktrees/` 下，不放进用户仓库。可选 setup 命令与 `.env` 复制，按项目设置。提交、推送、开 PR 只提供按钮，每次都需用户显式确认，不自动执行。
- **参考**：Claude Squad 的生命周期（新建、暂停、恢复、孤儿清理），ThinkRail 的「沉降」，HumanLayer 的 setup 与文件复制。
- **验证**：测试中用临时仓库覆盖新建、归档、恢复，并检查归档后目录已清理；真实回合确认 Agent 的工作目录是 worktree。

## 6. 阶段四：回合控制（中）

各项相互独立；每个适配器声明自己支持哪些控制，界面按声明显示入口。

| 功能 | Codex（已在 schema 中确认） | Claude | 其他 Agent |
|---|---|---|---|
| 4.1 运行中排队（A06） | loomd 队列，回合结束后发送 | 同左 | 同左 |
| 4.2 回合中引导 steer（A06） | `turn/steer` | 双向 stdin 已打开，回合中写入用户消息；需实测语义 | 不支持时退化为排队 |
| 4.3 分叉对话（A07） | `thread/fork` | `--resume <id> --fork-session` | 隐藏入口 |
| 4.4 编辑早先消息（A07 + A08） | `thread/fork` 到指定回合（需实测参数），或 `thread/revert`；文件用检查点回退 | `--resume-session-at`（隐藏参数，需实测）；文件用检查点回退 | 隐藏入口 |
| 4.5 侧问（A09） | 用 `thread/fork` 建只读分支，回答不写回父对话 | `--fork-session` 加只读档 | 隐藏入口 |

- **实现**：`Agent` 增加能力集合（与 `Agent.supports(_:)` 并列）；排队存在 loomd 内存中，并写一条 `queued` 事件，这样重启后能看见但不会自动发送；`Composer.swift` 运行时同时显示「排队」「引导」和停止按钮。侧问用现有 `AccessMode.read`，界面上是一个附着在对话旁的面板（参考 Morph Code Side Chat：只带父回合有限的进度摘要）。
- **验证**：每项都要有协议级测试（录制片段）；4.2、4.4 必须先跑真实回合确认语义，再开放入口。
- **依赖**：4.4 的文件回退依赖 2.2。

## 7. 阶段五：审批规则与会话资料（中）

### 5.1 「本对话始终允许同类操作」（A11）

- **结果**：审批卡片在允许 / 拒绝之外增加「本对话始终允许」：同一工具，命令类按前缀匹配。规则在对话设置中可见、可删除；Full 档不受影响，读取 `.env` 等现有拒绝规则仍然优先。
- **实现**：Codex 直接回 `acceptForSession`；Claude 和 ACP 由 loomd 按规则表代答，并记 `runtime` 事件，做法与现有 Full 档代答一致。新表 `permit_rules(conversation, tool, prefix)`。
- **参考**：AionUi 的三选项，HumanLayer 白名单，Morph Code 前缀规则。
- **验证**：规则匹配做单元测试；真实回合中同类命令第二次不再询问。

### 5.2 导入原生会话（A17）

- **结果**：在项目中列出 Loom 之外创建的 Claude Code、Codex 会话（标题、时间、消息数），选中后导入为 Loom 对话，之后可以原生续聊。
- **实现**：Codex 用 `thread/list` 和 `thread/read`；Claude 只读解析 `~/.claude/projects/<编码后的路径>/*.jsonl`，不修改原文件。导入的历史写入 `turns`，`conversations.native` 填原生 ID。
- **参考**：opcode、CloudCLI、Morph Code（⌘⇧I）。
- **验证**：用测试夹具 JSONL 与录制的 `thread/read` 响应做解析测试；导入后续聊一次真实回合。

### 5.3 全局搜索（A18）

- **结果**：⌘K 面板搜索所有对话的问题与回答，并显示片段预览。
- **实现**：SQLite FTS5 虚拟表索引 `turns.question`、`turns.answer`，由触发器同步；新增 daemon 方法 `search`；面板用 SwiftUI 实现。
- **验证**：迁移测试（已有数据库建立索引），查询测试。

## 8. 阶段六：daemon 升级不中断（大，最后做）

- **结果**：升级或重启 loomd 时，进行中的 Chat 回合和终端都不中断。
- **方案**：
  - 每个运行中的 Agent 进程由一个独立的会话 host 持有（同一可执行文件的子命令），loomd 通过用户私有 Unix socket 连接它，重启后重新连接并重放未读事件（参考 Agent Orchestrator ADR 0003，但用 Unix socket 而不是回环 TCP）。
  - 终端页的 PTY 可以用 `SCM_RIGHTS` 把 master fd 交给新 loomd（参考 Paradev）。
  - 无法接续时保留现有做法：标为 interrupted，下一回合原生续接。可选增加 Morph Code 式的自动续跑，但要有次数上限和明确提示。
- **风险**：进程归属、孤儿清理、协议版本兼容。开始前单独写设计文档并评审。
- **验证**：集成测试中在回合进行时重启 loomd，断言事件不丢、进程不重复。

## 9. 不做与暂缓

| 功能 | 原因 |
|---|---|
| 远程、Web、手机访问（A33） | 需要开放网络端口或中继，与本机 Unix socket 的安全边界冲突 |
| 内置浏览器（A36） | 需要 WebView，范围外 |
| MCP、技能管理（A29） | Chat 有意禁用 MCP |
| 多 Agent 编排、团队、Agent 间消息（A25、A26） | 先把单会话体验做完整 |
| 会话目标自动继续（A23） | Codex 已有 `thread/goal/*`，可在阶段四之后评估；需要预算与次数上限 |
| 多模型并跑（A27） | 依赖 worktree，价值待验证；阶段三之后再评估 |
| 写入用户全局 hook 配置、截屏识别审批、无审批默认跳过权限 | 见调研「不宜照搬」 |

## 10. 建议顺序与工作量

| 顺序 | 项 | 依赖 | 工作量 |
|---|---|---|---|
| 1 | 1.1 通知与角标 | — | 小 |
| 2 | 1.3 用量与耗时 | — | 小 |
| 3 | 1.2 侧栏排序与菜单栏 | 1.1 | 小 |
| 4 | 1.4 错误归类 | — | 小 |
| 5 | 2.1 Git 模块 | — | 小 |
| 6 | 2.2 检查点与撤销 | 2.1 | 中 |
| 7 | 2.3 改动视图与评论 | 2.2 | 中 |
| 8 | 4.1 排队 · 4.2 steer | — | 中 |
| 9 | 3 worktree 会话 | 2.1 | 中 |
| 10 | 4.3 分叉 · 4.5 侧问 | — | 中 |
| 11 | 5.1 始终允许规则 | — | 小 |
| 12 | 4.4 编辑早先消息 | 2.2、4.3 | 中 |
| 13 | 5.2 导入 · 5.3 搜索 | — | 中 |
| 14 | 6 升级不中断 | 单独设计 | 大 |

每完成一项，在 `docs/plans/<日期>/` 下另写实施记录，并在 [计划索引](../README.md) 登记。

## 11. 待确认

- 阶段一的通知是否默认开启（建议：审批默认开，完成和失败默认关）。
- worktree 存放位置：`LOOM_DATA_DIR/worktrees/`（建议，不污染仓库），或仓库同级目录。
- 菜单栏图标是否常驻，或只在有运行中的回合时显示。
