# Morph Code

[anymorph-ai/morph-code](https://github.com/anymorph-ai/morph-code) @ [`6d2d60c`](https://github.com/anymorph-ai/morph-code/tree/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659)（2026-12-10）· 4.1k ★ · SwiftUI + AppKit（macOS 15+）客户端，纯 Go 本机 daemon · MIT

## 定位

与 Loom 架构最接近的项目：原生 macOS SwiftUI App + 本机后台服务 + 独立 CLI。daemon 既能驱动本机官方 CLI（Antigravity `agy` 走 ACP、Claude Code、Codex app-server），也内置一个 Go 编写的 Agent 循环，可直接用 API key。

## 功能全景与技术架构

**SwiftUI 工作台 → Go daemon → 外部 CLI 或内置循环 → Git 与检查点**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 起步 | 桌面端选择目录、线程和后端。可以使用原生 CLI 的已有账号，也可配置内置循环所用的模型接口。导入历史、恢复进程和新建线程的依赖不同。 | [项目说明](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/README.md) |
| 并行处理 | 同一项目可开多个工作树和线程。后续提示可以依次排队，支持引导的适配器还能在当前回合中途追加。侧聊适合先查旁支问题。 | [项目说明](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/README.md) |
| 授权与观察 | 工具请求在卡片中展示，配合规则管理重复动作。菜单栏提示需要关注的任务，调度入口可安排后续运行，恢复时需要区分已完成与中断的尝试。 | [项目说明](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/README.md) |
| 验证修改 | 在 Git 面板核对路径和分支，预览页面通过 WKWebView 切换视口、拾取元素并检查网络与控制台，适合把可见问题重新交给 Agent。 | [项目说明](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/README.md) |
| 交付 | 回合级快照给出本轮差异与可恢复范围。PR 状态来自远端 Git 操作，文件恢复不会逆转已推送的结果。 | [项目说明](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/README.md) |

### 运行路径与状态归属

Go daemon 提供本机调用和事件流。外部协议由 harness 适配，内置 RunLoop 自己处理模型、工具注册和上下文。检查点对象库与 Git 操作模块分离，Mac 侧桥接负责发现和连接服务。两条执行路径支持的控制动作需单独判断。

**源码入口**　[守护进程](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/cmd/morphcode/daemon.go) · [模型循环](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/agent/loop.go) · [Claude协议](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/harness/claude_adapter.go) · [文件快照](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/checkpoint/checkpoint.go) · [远端PR](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/gitops/remote_pr.go) · [Mac桥接](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/apple/Packages/MorphCore/Sources/MorphCore/Sync/MacBridgeAgent.swift) · [定时工具](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/agent/tools_schedule.go)

## 按回合撤销和用户 Git 状态

每个回合前后各拍一次工作区快照，就能列出本轮改变的文件并支持恢复。用户自己的暂存区可能早已有别的修改，不能拿它当临时快照区。

Go daemon 把 Git tree 存到自身数据目录的对象库，只读工作仓库。默认跳过大于 10 MiB 的未跟踪文件，以及超过 2000 个文件的未跟踪目录。非仓库父目录另有嵌套仓库数量限制。

**Loom 验收建议**　预览里列出不在保护范围内的路径。准备已暂存补丁和大型未跟踪文件，执行一次恢复，核对索引保持原状且界面没有承诺恢复被排除的文件。

文档与实现　[README.md](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/README.md) · [checkpoint.go L1](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/checkpoint/checkpoint.go#L1)

[检索该产品的文档](../sources.html#a18) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | SwiftUI + AppKit |
| U2 后台 | Go daemon |
| U3 与本机 Agent 的通信 | Claude：stream-json，需要审批时切到双向 + `--permission-prompt-tool stdio`；Codex：app-server；Antigravity：ACP；另有内置 Agent |
| U4 / U5 状态与审批 | 协议事件；审批以 `control_request` / `control_response` 往返 |
| U6 客户端与后台 | 本机 HTTP + SSE（127.0.0.1:4415） |
| U7 存储 | SQLite + FTS5；独立 git 对象库存检查点 |

### 实现细节

- **分层**：`apple/Packages/MorphCore`（Swift 6：SQLite + FTS5、模型、同步）、`apple/Apps/Shared`（SwiftUI 工作区、侧栏、检查器、终端、网页预览）、`apple/Apps/MorphMac`（入口、MenuBarExtra、daemon 生命周期）；`morphcode/` 是 Go CLI 与 daemon，`127.0.0.1:4415` 上提供 HTTP + SSE 的 `/v1/code/*` API。[README#Architecture](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/README.md#architecture)
- **Claude 适配**：`claude -p --output-format stream-json --verbose --permission-mode …`；需要审批或提问时改用双向 stream-json（`--input-format stream-json --permission-prompt-tool stdio`），审批以 `control_request` / `control_response` 往返；续聊 `--resume`，分叉 `--resume X --fork-session`。[claude_adapter.go#L20-L40](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/harness/claude_adapter.go#L20-L40) · [#L298-L309](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/harness/claude_adapter.go#L298-L309)
- **每回合 git 检查点**：快照是 git tree，存在 daemon 数据目录下的私有对象库；通过 `GIT_INDEX_FILE`、`GIT_OBJECT_DIRECTORY` 和 alternates 读取用户仓库，不写用户仓库的 index、objects 和 refs。未跟踪的大文件、文件过多的目录、依赖缓存目录排除；每个工作区只保留最近 N 个回合。[checkpoint.go](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/checkpoint/checkpoint.go)
- **daemon 重启接续**：优雅退出时暂停所有回合并等待落盘；新 daemon 启动后用「完成被中断的请求、不要重做已完成部分」的提示自动续跑，崩溃导致的续跑有次数上限，防止崩溃循环。[restart.go](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/server/restart.go)

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ | **内置 Agent 与自定义 provider**：API key、OpenAI/Anthropic 兼容端点 | 不适用：Loom 只编排本机 Agent |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | — | — |
| B4 | 工具审批与权限档位 | ✓ 三档 + 规则 | **审批卡片 + 规则**：行内审批、命令前缀白名单、Allow/Ask/Deny 规则、Plan / Default / Full Access 三档（另见 A11） | 部分已有（三档审批）；白名单与规则可借鉴 |
| B5 | 多会话并行 | ✓ | **多线程 + worktree 并行**：多仓库、多 worktree 同时运行独立线程（另见 A01） | 可借鉴 |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ✓ | — | — |
| B8 | 内置终端 | ✓ | **PTY 终端**：每个项目或 worktree 的交互 shell，可分屏 | 已有（终端页） |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A01 | **多线程 + worktree 并行**（A01 Worktree 隔离） | 见上方基础功能 B5 | A01：001、005、008、010、011、012、013、014、016、017 | 可借鉴 |
| A03、A02 | **Git 面板**（A03 提交、推送与 PR；A02 Diff 审阅与行评论回送） | 行内 hunk diff、暂存/撤销 hunk、提交、分支、worktree、`gh` PR 检查与日志 | A03：001、005、008、011、012、013、016、017；A02：005、008、009、010、012、014、016 | 可借鉴 |
| A03 | **PR 监视**（A03 提交、推送与 PR） | 跟踪 PR 检查状态 | A03：001、005、008、011、012、013、016、017 | 可借鉴（低优先级） |
| A06 | **追问排队**（A06 回合中排队 / 引导） | 回合进行中输入的消息进入队列托盘，依次发送 | A06：001、005、008、012 | 可借鉴 |
| A06 | **回合中引导（steer）**（A06 回合中排队 / 引导） | `POST /threads/{id}/steer`，消息经 stdin 送进运行中的 Claude 回合 | A06：001、005、008、012 | 可借鉴 |
| A07 | **线程分叉**（A07 分叉、编辑早先消息） | 原生 fork（Claude `--fork-session`、Codex、agy） | A07：001、005、006、007、008、011、012 | 可借鉴 |
| A08 | **每回合检查点与回退**（A08 检查点与回退） | 列出回合改动的文件，一键还原 | A08：001、007、010 | 可借鉴，推荐此实现 |
| A09 | **侧聊（Side Chat）**（A09 侧问） | 从父线程会话分叉出只读子线程提问，不影响父线程；可转为独立线程 | A09：012 | 可借鉴，设计成熟 |
| A11 | **审批卡片 + 规则**（A11 审批规则） | 见上方基础功能 B4 | A11：001、003、014 | 部分已有（三档审批）；白名单与规则可借鉴 |
| A16 | **菜单栏**（A16 全局状态总览） | MenuBarExtra 显示状态 | A16：002、004、011、012、013、019 | 可借鉴 |
| A17 | **CLI 会话导入**（A17 导入 / 发现原生 CLI 会话） | 导入本机 Claude Code / Codex 会话（⌘⇧I） | A17：007、012、019 | 可借鉴 |
| A20 | **重启后自动续跑**（A20 后台升级或重启不中断） | 优雅退出时暂停回合，新 daemon 自动续跑，崩溃续跑有次数上限，见「底层与通信」 | A20：008、011 | 可借鉴：Loom 标为 interrupted，下一回合续接 |
| A24 | **定时运行**（A24 定时任务与事件自动化） | RRULE 定时任务 | A24：001、002、003、004、008、009、010、011、012、013、014、015 | 可借鉴（低优先级） |
| A36 | **网页预览**（A36 内置浏览器与预览） | 内置 WKWebView：视口切换、元素拾取、截图到输入框、Console/Network | A36：003、004、005、008、010、011、012、013、015 | 不适用于当前范围 |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 自动压缩上下文 | 长对话自动 compact | 不适用（交给各 CLI） |
| 生命周期 hooks | PreToolUse、PostToolUse、Notification、Stop | 可借鉴 |
| 命令面板 | 全局命令面板 | 可借鉴 |
| 归档 | 线程归档视图 | 可借鉴 |
| 语音听写 | 输入框语音 | 不适用 |

## 值得参考的实现

- **检查点**是 Loom 实现「回退本回合改动」的最佳对照：不碰用户仓库状态、有大小与数量上限、按回合保留。
- **Claude 双模式**：不需要审批的回合用单向流，需要时切换到 `--permission-prompt-tool stdio`。Loom 的 Claude 适配可对照其 `control_request` 处理。
- **侧聊的边界**：只读、带上父回合的有限进度（步数和字符数上限）、不回写父线程。[side_chat.go](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/server/side_chat.go)
- **重启自动续跑**与 Loom 当前「标为 interrupted」不同；可作为可选行为，但要有次数上限和明确提示。

## 不宜照搬

- 本机 HTTP 端口加 token，Loom 用用户私有 Unix socket 更收敛。
- SwiftUI 文件单个超过 150 KB（如 `MorphCodeInspectorView.swift`），不适合作为代码组织参考。
