# Claude Squad

[smtg-ai/claude-squad](https://github.com/smtg-ai/claude-squad) @ [`070eb93`](https://github.com/smtg-ai/claude-squad/tree/070eb9387cda2be2e64aa1a32ee81be160c457a1)（2026-11-13）· 9.0k ★ · Go（Bubble Tea TUI），约 7300 行 · AGPL-3.0

## 定位

终端里的多 Agent 管理器。每个任务等于「一个 tmux 会话 + 一个 git worktree 分支」，在一个 TUI 中切换、预览、看 diff、提交推送。默认程序为 `claude`，可通过配置换成 `codex`、`gemini`、`aider` 等任意命令。

## 功能全景与技术架构

**TUI 列表 → 任务实例 → Git 工作树与 tmux → 预览或人工接管**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 新建 | 选择默认 Agent 或 profile，按 n 建任务，N 建带初始提示的任务。新分支和目录把不同实现分开，每个实例拥有终端。 | [项目说明](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/README.md) |
| 观察 | 在列表切换实例，预览终端最近输出，用 Tab 切到 diff 查看实际改动。后台进程仍可继续，用户无需挨个进入终端询问状态。 | [项目说明](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/README.md) |
| 接管 | 按 Enter 或 o 附着到对应 tmux 会话，直接使用原生 CLI，脱离后回到列表。自动接受模式改变人工确认方式，应与普通后台运行分开选择。 | [项目说明](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/README.md) |
| 交付 | s 负责提交和推送，c 用于提交、暂停并检出。暂停后分支保留，r 恢复运行；主动删除实例与临时离开终端有不同后果。 | [项目说明](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/README.md) |
| 恢复 | 启动时从保存的实例重建列表，核对 tmux 与工作树。分支占用、终端消失和正常暂停需要不同恢复动作，已有目录中的手工改动需要保留。 | [项目说明](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/README.md) |

### 运行路径与状态归属

Go 的界面事件循环管理选择和快捷操作。Instance 汇聚仓库、分支、基线和终端标识，Git 封装负责工作树，tmux 封装负责交互。存储层序列化实例元数据，无法凭记录还原已经死亡的进程内存。

**源码入口**　[实例状态](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/instance.go) · [工作树操作](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/git/worktree.go) · [终端托管](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/tmux/tmux.go) · [实例保存](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/storage.go) · [界面事件](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/app/app.go) · [配置](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/config/config.go) · [后台任务](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/daemon/daemon.go)

## 暂停工作树与终端意外消失

正常暂停会移除工作树并保留分支。另一个进入暂停态的原因是原先的 tmux 会话意外消失，这时工作目录和未提交文件可能都还在。

恢复前检查任务是否已启动、是否处于暂停、分支有没有被其他目录占用。代码特别区分原目录还在的情况，避免重建工作树时丢弃本地修改。随后检查 tmux 是否仍存在。

**Loom 验收建议**　记录进入暂停的原因。模拟主动暂停、终端崩溃、分支被占用三种情况，分别提供恢复、重新附着或解释阻塞的入口。

文档与实现　[README.md](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/README.md) · [instance.go L509](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/instance.go#L509) · [storage.go](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/storage.go)

[检索该产品的文档](../sources.html#a16) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Go TUI（Bubble Tea） |
| U2 后台 | 可选 AutoYes 后台进程 |
| U3 与本机 Agent 的通信 | 在 tmux 会话中运行任意 CLI 命令 |
| U4 / U5 状态与审批 | 抓屏哈希判断有无更新，匹配提示文字判断等待输入 |
| U6 客户端与后台 | 进程内 |
| U7 存储 | JSON 文件 |

相关功能：

- **状态检测**（U4）：抓屏哈希与提示文字匹配。对 Loom：已有更可靠的方案（OSC 7501 / Claude hooks）。

### 实现细节

- **tmux 托管进程**：每个实例一个命名 tmux 会话；预览通过 `capture-pane` 抓屏，进入时 attach，`ctrl-q` 脱离。[tmux.go](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/tmux/tmux.go)
- **状态靠抓屏推断**：比较屏幕内容哈希判断「有更新」，匹配 Claude 审批提示文字判断「等待输入」；还会识别「Do you trust the files in this folder?」并自动回车。[tmux.go#L161-L255](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/tmux/tmux.go#L161-L255)
- **worktree**：集中放在 `~/.claude-squad/worktrees/`，从当前 HEAD 新建分支并记录 base commit，用于后续 diff。[worktree_ops.go#L83-L114](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/git/worktree_ops.go#L83-L114)
- **暂停 / 恢复**：Checkout（`c`）提交改动后移除 worktree、保留分支，状态为 Paused；Resume 时重建 worktree。[instance.go](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/instance.go)
- **AutoYes 守护进程**：TUI 退出后可留一个后台进程，轮询所有实例，遇到审批提示就按回车。[daemon.go](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/daemon/daemon.go)
- 实例状态存 JSON（`~/.claude-squad/`），无数据库。

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ 任意命令 | — | — |
| B2 | 会话管理 | 部分 | **带初始提示创建**：`N` 新建时直接附第一条指令 | 已有（Chat 首条消息） |
| B3 | 结构化消息流 | ✗ | — | — |
| B4 | 工具审批与权限档位 | ✗ | **AutoYes**：自动接受所有提示，含后台守护 | 不适用：与 Loom 审批模型冲突；Loom 的「全部授权」走协议层 |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | — | — | — |
| B8 | 内置终端 | ✓ tmux | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A01 | **一任务一 worktree**（A01 Worktree 隔离） | 自动建分支和 worktree，记录 base commit，实例间互不干扰 | A01：001、005、008、010、011、012、013、014、017、018 | 可借鉴：Loom 尚无 worktree 隔离 |
| A01 | **暂停 / 恢复**（A01 Worktree 隔离） | 提交后释放 worktree 但保留分支，节省磁盘 | A01：001、005、008、010、011、012、013、014、017、018 | 可借鉴 |
| A01 | **从已有分支创建**（A01 Worktree 隔离） | 分支选择器，支持搜索远程分支 | A01：001、005、008、010、011、012、013、014、017、018 | 可借鉴 |
| A02 | **预览 / Diff 双标签**（A02 Diff 审阅与行评论回送） | 选中实例时右侧在终端预览和相对 base 的 diff 之间切换，附增删统计 | A02：005、008、009、010、012、014、018 | 可借鉴：终端页加「改动」视图 |
| A03 | **提交并推送**（A03 提交、推送与 PR） | `s` 一键 commit + push，可打开分支页面 | A03：001、005、008、011、012、013、017、018 | 可借鉴（需显式确认） |
| A30 | **Profiles**（A30 自定义 Agent、预设） | 多套启动命令，新建时左右切换 | A30：007、010 | 已有（Agent 设置与选择器） |

## 值得参考的实现

- worktree 生命周期（新建、从已有分支、暂停时移除、恢复时重建、孤儿目录清理）完整且代码短，适合作为 Loom 在 LoomCore 中实现 worktree 管理的对照。[session/git/](https://github.com/smtg-ai/claude-squad/tree/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/git)
- base commit 记录：diff 始终相对创建时的提交，而不是相对主分支的当前状态。

## 不宜照搬

- 用屏幕文字匹配判断审批和信任提示，CLI 改文案就会失效；Loom 已有结构化协议和 OSC 状态。
- 自动信任文件夹、自动回车属于替用户做安全决定。
