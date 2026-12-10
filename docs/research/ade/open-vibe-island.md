# Open Island（open-vibe-island）

[Octane0411/open-vibe-island](https://github.com/Octane0411/open-vibe-island) @ [`da67b31`](https://github.com/Octane0411/open-vibe-island/tree/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c)（2026-12-09）· 2.1k ★ · Swift Package（SwiftUI + AppKit）· GPL-3.0

## 定位

不托管 Agent，只「旁观」用户已在终端或 IDE 中运行的 Agent：在刘海区域或屏幕顶部显示所有会话状态，弹出审批和提问，点击跳回对应终端标签。支持 Claude Code 及其分支（Qoder、Qwen Code、Factory、CodeBuddy、Kimi 等）、Codex CLI 与 Codex 桌面版、Cursor、Gemini CLI、OpenCode、Grok、Hermes 等。

## 架构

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

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 全局会话总览 | 刘海浮层列出所有 Agent 会话及状态 | 可借鉴：菜单栏显示 loomd 中的运行与待审批 |
| 浮层审批与提问 | 权限请求直接在浮层允许/拒绝 | 可借鉴：Loom 审批只在窗口或 CLI 中 |
| 跳回终端 / IDE | 一键聚焦原终端标签或 IDE 工作区 | 不适用（Loom 终端在 App 内） |
| 外部会话发现 | 从 `~/.claude/projects/` 等 transcript 和 `ps`/`lsof` 进程发现活跃会话 | 可借鉴：显示 Loom 之外运行的 Agent |
| hook 安装 / 卸载 / 健康检查 | 写入各 Agent 配置；检查过期路径和第三方 hook 冲突 | 部分已有（`loom hook install claude`）；健康检查可借鉴 |
| 用量面板 | Claude、Codex 额度与用量 | 可借鉴 |
| 通知音 | 可配置系统提示音 | 可借鉴 |
| 子 Agent 生命周期 | 显示子 Agent 开始和结束 | 可借鉴 |
| 自动更新 | Sparkle，签名公证 DMG | 可借鉴（发布阶段） |
| 中英文界面 | i18n | 不适用（Loom 统一中文） |

## 值得参考的实现

- **hook 桥接模式**与 Loom 的 OSC 7501 / Claude 状态钩子互补：hook 能拿到审批请求并回写决定，适用于 Loom 终端页中运行的交互式 CLI。fail-open 与分级超时可直接沿用。
- **HookHealthCheck**：检查 hook 命令路径是否过期、与其他工具的 hook 是否冲突。[HookHealthCheck.swift](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandCore/HookHealthCheck.swift)
- **纯 reducer 管理会话状态**，便于测试事件序列。

## 不宜照搬

- 写入用户全局配置（`~/.claude/settings.json` 等）。Loom 目前通过启动参数传入 hook 配置、不改用户文件，这一点应保持。
