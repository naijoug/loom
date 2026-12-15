# Open Island（open-vibe-island）

[Octane0411/open-vibe-island](https://github.com/Octane0411/open-vibe-island) @ [`da67b31`](https://github.com/Octane0411/open-vibe-island/tree/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c)（2026-12-09）· 2.1k ★ · Swift Package（SwiftUI + AppKit）· GPL-3.0

## 定位

不托管 Agent，只「旁观」用户已在终端或 IDE 中运行的 Agent：在刘海区域或屏幕顶部显示所有会话状态，弹出审批和提问，点击跳回对应终端标签。支持 Claude Code 及其分支（Qoder、Qwen Code、Factory、CodeBuddy、Kimi 等）、Codex CLI 与 Codex 桌面版、Cursor、Gemini CLI、OpenCode、Grok、Hermes 等。

## 功能全景与技术架构

**Agent hook 或扩展 → 本地桥接服务 → 会话状态 → 菜单栏与浮层**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 接入 | 为使用的 CLI 安装 hook，Pi 系使用扩展。设置中保存每个 Agent 的选择，健康检查发现配置缺失时需要区分从未选择和明确卸载。 | [hooks](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/docs/hooks.md) |
| 观察 | 聚合外部会话与子任务状态，按来源和运行情况展示。完成、等待用户、使用额度等信息在浮层或面板中查看，不需要把整个项目迁入新工作台。 | [项目说明](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/README.md) |
| 审批与提问 | 可阻塞的来源能等待用户选择，桥接服务将结果返回原调用方。只上报的扩展仍可展示状态和通知，用户需要回到原终端处理。 | [hooks](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/docs/hooks.md) |
| 跳回现场 | 选择任务后根据终端类型和会话元数据定位原窗口。声音、用量显示和会话总览是伴随功能，真实命令和历史仍由原 CLI 持有。 | [项目说明](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/README.md) |
| 运维 | 更新、切换 CLI 或恢复设置后检查 hook 是否仍有效，卸载则按 Agent 处理。配置写入、已收到事件和进程仍可控制是三个不同事实。 | [项目说明](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/README.md) · [hooks](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/docs/hooks.md) |

### 运行路径与状态归属

OpenIslandHooks 把标准输入事件通过 Unix socket 送到 BridgeServer。AgentSession 保存来源与附着状态，待决审批绑定客户端连接。不同 Agent 各有解析和用量模块，TerminalJumpService 仅负责桌面跳转。

**源码入口**　[桥接服务](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandCore/BridgeServer.swift) · [会话模型](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandCore/AgentSession.swift) · [终端定位](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandApp/TerminalJumpService.swift) · [Claude回调](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandCore/ClaudeHooks.swift) · [Codex连接](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandCore/CodexAppServer.swift) · [用量读取](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandCore/CodexUsage.swift) · [安装管理](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandApp/HookInstallationCoordinator.swift)

## 用户卸载 hook 后，下一次启动怎么办

菜单栏聚合多个 Agent 的状态。托管 CLI hook 能在支持阻塞的来源上通过标准输出返回指令，Pi 系扩展只上报事件。两者都能通知用户，可交互程度不同。

事件经 Unix socket 转交给应用。设置模型用 untouched、installed、uninstalled 记录用户意图，以稳定的 Agent 名称作为持久化键。设计要求启动流程尊重明确卸载，不能把卸载当成首次发现。

**Loom 验收建议**　升级后重新扫描 Agent 时，分别显示从未设置、用户已停用、已启用但文件损坏。只对最后一种提供修复，单向来源不展示会让用户误以为可直接答复的按钮。

文档与实现　[hooks.md L3](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/docs/hooks.md#L3) · [AgentHookIntent.swift L3](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandCore/AgentHookIntent.swift#L3) · [ClaudeHooks.swift](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandCore/ClaudeHooks.swift)

[检索该产品的文档](../sources.html#a19) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Swift（SwiftUI + AppKit）刘海浮层 |
| U2 后台 | App 自身 |
| U3 与本机 Agent 的通信 | 不托管，旁观用户在外部终端运行的 Agent |
| U4 / U5 状态与审批 | 各 Agent 的 hooks 调用一个小 CLI，经 Unix socket 把事件送进 App；审批结果由 hook 回写 |
| U6 客户端与后台 | Unix socket（换行分隔 JSON） |
| U7 存储 | 会话持久化文件 |

### 实现细节

一个 Swift Package 四个 target：[docs/architecture.md](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/docs/architecture.md)

| Target | 作用 |
|---|---|
| OpenIslandApp | 菜单栏、刘海浮层、设置 |
| OpenIslandCore | 模型、Unix socket 桥、hook 解析、会话持久化 |
| OpenIslandHooks | 被 Agent hook 调用的小 CLI，把 stdin 的 JSON 转发到 socket |
| OpenIslandSetup | 安装器，写各 Agent 的 hook 配置（如 `~/.codex/config.toml`） |

- **数据流**：Agent → hook 子进程 → Unix socket（换行分隔 JSON）→ App 内 `BridgeServer` → `AppModel`；需要答复的事件（审批）由 App 回写，hook 子进程输出 JSON 指令给 Agent。
- **fail open**：App 没运行时 hook 静默退出，不影响 Agent；普通事件超时 45 秒，审批事件用更长的交互超时。[OpenIslandHooksCLI.swift#L66-L100](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandHooks/OpenIslandHooksCLI.swift#L66-L100)
- **状态**：`SessionState.apply(_:)` 纯 reducer 是会话变更的唯一入口；模型均为 `Sendable` + `Codable`。
- **跳回终端**：按终端分别实现（Terminal.app/iTerm2 用 AppleScript 与 TTY，Ghostty 窗口 ID，cmux 用其 socket API，WezTerm/Kaku/Zellij 用 CLI，tmux 逐级 select，Warp 查其 SQLite）。[TerminalJumpService.swift](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandApp/TerminalJumpService.swift)

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ 旁观 | — | — |
| B2 | 会话管理 | 部分（发现） | — | — |
| B3 | 结构化消息流 | ✗ | — | — |
| B4 | 工具审批与权限档位 | ✓ 浮层审批 | **浮层审批与提问**：权限请求直接在浮层允许/拒绝（另见 A13） | 部分已有：Loom 可在系统通知中允许或拒绝；无浮层提问 |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | — | — | — |
| B7 | 模型选择 | — | — | — |
| B8 | 内置终端 | ✗ 外部 | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A13 | **通知音**（A13 通知与注意力分级） | 可配置系统提示音 | A13：004、005、006、008、011、012、013 | 可借鉴 |
| A13 | **子 Agent 生命周期**（A13 通知与注意力分级） | 显示子 Agent 开始和结束 | A13：004、005、006、008、011、012、013 | 可借鉴 |
| A13 | **浮层审批与提问**（A13 通知与注意力分级） | 见上方基础功能 B4 | A13：004、005、006、008、011、012、013 | 部分已有：Loom 可在系统通知中允许或拒绝；无浮层提问 |
| A14 | **用量面板**（A14 用量与额度） | Claude、Codex 额度与用量 | A14：001、002、007、010、013、014、015、017 | 可借鉴 |
| A15 | **hook 安装 / 卸载 / 健康检查**（A15 错误归类与运行诊断） | 写入各 Agent 配置；检查过期路径和第三方 hook 冲突 | A15：002、010、012 | 部分已有（`loom hook install claude`）；健康检查可借鉴 |
| A16 | **全局会话总览**（A16 全局状态总览） | 刘海浮层列出所有 Agent 会话及状态 | A16：002、004、011、012、013、018 | 部分已有：Loom 菜单栏列出待处理会话与审批数 |
| A17 | **外部会话发现**（A17 导入 / 发现原生 CLI 会话） | 从 `~/.claude/projects/` 等 transcript 和 `ps`/`lsof` 进程发现活跃会话 | A17：007、012、018 | 可借鉴：显示 Loom 之外运行的 Agent |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 跳回终端 / IDE | 一键聚焦原终端标签或 IDE 工作区 | 不适用（Loom 终端在 App 内） |
| 自动更新 | Sparkle，签名公证 DMG | 可借鉴（发布阶段） |
| 中英文界面 | i18n | 不适用（Loom 统一中文） |

## 值得参考的实现

- **hook 桥接模式**与 Loom 的 OSC 7501 / Claude 状态钩子互补：hook 能拿到审批请求并回写决定，适用于 Loom 终端页中运行的交互式 CLI。fail-open 与分级超时可直接沿用。
- **HookHealthCheck**：检查 hook 命令路径是否过期、与其他工具的 hook 是否冲突。[HookHealthCheck.swift](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandCore/HookHealthCheck.swift)
- **纯 reducer 管理会话状态**，便于测试事件序列。

## 不宜照搬

- 写入用户全局配置（`~/.claude/settings.json` 等）。Loom 目前通过启动参数传入 hook 配置、不改用户文件，这一点应保持。
