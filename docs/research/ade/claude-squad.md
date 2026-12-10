# Claude Squad

[smtg-ai/claude-squad](https://github.com/smtg-ai/claude-squad) @ [`070eb93`](https://github.com/smtg-ai/claude-squad/tree/070eb9387cda2be2e64aa1a32ee81be160c457a1)（2026-11-13）· 9.0k ★ · Go（Bubble Tea TUI），约 7300 行 · AGPL-3.0

## 定位

终端里的多 Agent 管理器。每个任务等于「一个 tmux 会话 + 一个 git worktree 分支」，在一个 TUI 中切换、预览、看 diff、提交推送。默认程序为 `claude`，可通过配置换成 `codex`、`gemini`、`aider` 等任意命令。

## 架构

- **tmux 托管进程**：每个实例一个命名 tmux 会话；预览通过 `capture-pane` 抓屏，进入时 attach，`ctrl-q` 脱离。[tmux.go](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/tmux/tmux.go)
- **状态靠抓屏推断**：比较屏幕内容哈希判断「有更新」，匹配 Claude 审批提示文字判断「等待输入」；还会识别「Do you trust the files in this folder?」并自动回车。[tmux.go#L161-L255](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/tmux/tmux.go#L161-L255)
- **worktree**：集中放在 `~/.claude-squad/worktrees/`，从当前 HEAD 新建分支并记录 base commit，用于后续 diff。[worktree_ops.go#L83-L114](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/git/worktree_ops.go#L83-L114)
- **暂停 / 恢复**：Checkout（`c`）提交改动后移除 worktree、保留分支，状态为 Paused；Resume 时重建 worktree。[instance.go](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/instance.go)
- **AutoYes 守护进程**：TUI 退出后可留一个后台进程，轮询所有实例，遇到审批提示就按回车。[daemon.go](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/daemon/daemon.go)
- 实例状态存 JSON（`~/.claude-squad/`），无数据库。

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 一任务一 worktree | 自动建分支和 worktree，记录 base commit，实例间互不干扰 | 可借鉴：Loom 尚无 worktree 隔离 |
| 预览 / Diff 双标签 | 选中实例时右侧在终端预览和相对 base 的 diff 之间切换，附增删统计 | 可借鉴：终端页加「改动」视图 |
| 提交并推送 | `s` 一键 commit + push，可打开分支页面 | 可借鉴（需显式确认） |
| 暂停 / 恢复 | 提交后释放 worktree 但保留分支，节省磁盘 | 可借鉴 |
| 从已有分支创建 | 分支选择器，支持搜索远程分支 | 可借鉴 |
| 带初始提示创建 | `N` 新建时直接附第一条指令 | 已有（Chat 首条消息） |
| Profiles | 多套启动命令，新建时左右切换 | 已有（Agent 设置与选择器） |
| AutoYes | 自动接受所有提示，含后台守护 | 不适用：与 Loom 审批模型冲突；Loom 的「全部授权」走协议层 |
| 状态检测 | 抓屏哈希与提示文字匹配 | 已有更可靠的方案（OSC 7501 / Claude hooks） |

## 值得参考的实现

- worktree 生命周期（新建、从已有分支、暂停时移除、恢复时重建、孤儿目录清理）完整且代码短，适合作为 Loom 在 LoomCore 中实现 worktree 管理的对照。[session/git/](https://github.com/smtg-ai/claude-squad/tree/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/git)
- base commit 记录：diff 始终相对创建时的提交，而不是相对主分支的当前状态。

## 不宜照搬

- 用屏幕文字匹配判断审批和信任提示，CLI 改文案就会失效；Loom 已有结构化协议和 OSC 状态。
- 自动信任文件夹、自动回车属于替用户做安全决定。
