# 每回合改动、撤销与行评论

2026-12-10 · 已实施：只读部分见第 7 节（2026-12-14），撤销与行评论见[自我迭代计划](../2026-12-23/09:53-self-development-loop.md)（2026-12-23）。对应 [ADE 路线图](08:50-ade-roadmap.md) 的 3.1–3.3（A08、A02）。三份优先计划中的第三份，工作量最大，也是 Loom 与同类产品差距最大的一项。与 [注意力与通知](09:23-attention-notifications.md)、[用量与错误归类](09:23-usage-and-errors.md) 互不依赖。

## 1. 目标

1. Chat 的每个可写回合结束后，回合卡片显示「改动 N 个文件 +a −d」。
2. 打开后，左边是文件列表，右边是按 hunk 显示的 diff。
3. 「撤销本回合」只恢复本回合改过、且之后没有被再次改动的文件。有冲突的文件列出来，不覆盖。撤销本身也可以再撤销。
4. 在 diff 中选中几行写评论，所有评论汇成一条消息放进输入框，由用户检查后发送。
5. Loom 不写入用户仓库的 index、objects、refs、hooks 或配置。

不在范围内：
- 非 git 项目（入口隐藏）。
- Codex `turn/diff/updated` 的实时预览。
- 按 hunk 部分撤销。
- 提交、推送、PR（属于路线图阶段四）。
- Research 回合（只读，不做快照）。

## 2. 现状（已核实）

- **git**：LoomCore 与 App 都不调用 git。本机 `git` 为 2.53.0，`/usr/bin/git` 是 Xcode 的转发程序（`xcode-select -p` 指向 Xcode）。没有 Command Line Tools 的机器上，运行它会弹出安装对话框。
- **回合生命周期**（`src/Core/LoomCore/Service.swift`）：
  - 第 98–115 行在一个事务里插入 `turns` 和 `started` 事件。
  - 第 157–190 行组装 `AgentCall` 并执行。
  - 第 219–230 行在一个事务里写终态。
  - 快照可以插在执行前和写终态前。
- **工作目录**：`Store.directory(_:)`（`Store.swift:405`）返回项目路径，并校验它不是符号链接、仍然存在。没有项目的 Chat 用 `runtime-v2/workspaces/<id>`。
- **并发**：租约按对话加锁（`Store.lease`），同一项目的两个对话可以同时运行。
- **子进程**：Agent 用 `Transport`（`Transport.swift:29`），`DaemonWire.swift:175` 用 `Process` 启动 `loomd`。没有通用的「运行一个短命令并取输出」的辅助函数。
- **diff 渲染**：`AnswerText.swift` 的 `CodeBlock.diffBody`（第 651 行起）与 `DiffLine` 按行着色，但只是文本，没有行号和选择。
- **输入框**：`Workspace.draft` 按对话保存草稿（`Workspace.swift:70`），可以直接写入评论。
- **路径安全**：Research 打开引用时按目录句柄逐级解析，防止符号链接逃逸（`Research.swift`），撤销写文件时可以照这个做法。

## 3. 设计

### 3.1 Git 模块（`src/Core/LoomCore/Git.swift`）

- **选择可执行文件**：
  - 优先使用登录 shell 环境 `PATH` 中的 `git`。
  - 只有 `xcode-select -p` 成功时才使用 `/usr/bin/git`。
  - 都没有时，项目视为「不支持检查点」，不弹出安装对话框。
- **运行方式**：
  - 用 `Process` 直接执行，不经过 shell。
  - 环境只带 `PATH`、`HOME`、`LANG`，以及 `GIT_OPTIONAL_LOCKS=0`、`GIT_TERMINAL_PROMPT=0`。
  - 统一加上 `-c core.hooksPath=/dev/null -c core.fsmonitor=false`。
  - 设超时（默认 10 秒）和输出上限。
- **函数**：
  - `repository(at:)`：返回 git 目录、公共目录和 HEAD tree。
  - `snapshot(project:store:) -> tree`。
  - `diff(store:from:to:) -> [FileChange]`。
  - `blob(store:tree:path:) -> (Data, mode)?`。
  - `hashFile(_:) -> oid`（`hash-object --no-filters`）。

### 3.2 快照库

- **位置**：每个项目一个私有裸库，`runtime-v2/checkpoints/<project-id>.git`。
  - `objects/info/alternates` 指向用户仓库的对象目录，复用已有对象，不复制整个仓库。
  - 用户仓库从不被写入。
- **做快照**（加项目级文件锁 `checkpoints/<project-id>.lock`）：
  1. 设置 `GIT_DIR=<私有库>`、`GIT_WORK_TREE=<项目>`、`GIT_INDEX_FILE=<私有库>/index`。index 按项目长期保留，git 可以用文件状态缓存跳过未变化的文件，大仓库不必每次重新计算全部内容。
  2. 第一次使用时，`read-tree <用户 HEAD tree>`。
  3. 未跟踪文件中超过 5 MB 的，用 `:(exclude)` 跳过，并记录一条 `runtime` 事件。
  4. 对 git-lfs 加上 `-c filter.lfs.clean= -c filter.lfs.process= -c filter.lfs.required=false`，存储工作区的原始字节。
  5. `add -A` 后 `write-tree`，并用 `refs/loom/<turn>/before|after` 保留引用。
- **忽略规则**：工作区中的 `.gitignore` 和用户的全局 excludes 都会生效；用户仓库的 `.git/info/exclude` 不会自动生效（GIT_DIR 是私有库），所以每次快照前把它复制到私有库的 `info/exclude`。
- **回合结束**：把本回合涉及文件在 `before` 中的 blob 写入私有库，避免以后用户 `gc` 掉 alternates 中的对象，导致无法撤销。
- **保留**：每个项目保留最近 50 个回合。超出的删除引用；每 20 个回合在后台运行一次 `gc --prune=now`。
- **新表**：

```sql
CREATE TABLE checkpoints(turn TEXT PRIMARY KEY REFERENCES turns(id), project TEXT NOT NULL,
  before TEXT NOT NULL, after TEXT, kind TEXT NOT NULL,   -- kind: turn | revert
  files INTEGER, additions INTEGER, deletions INTEGER, overlap INTEGER NOT NULL DEFAULT 0)
```

- **接入 Service**：
  - Chat 回合、项目是 git 仓库、档位不是 `read` 时：在插入 `turns` 之后、启动 Agent 之前做 `before` 快照；在写终态之前做 `after` 快照，然后统计改动。取消、失败、超时的回合也做 `after`，因为它们可能已经改了文件。
  - 快照失败或超时只记 `runtime` 事件，回合照常进行。
  - `overlap`：回合期间，同一项目有另一个回合也在运行，就标记为 1。界面提示「改动可能包含另一回合的内容」。

### 3.3 撤销

`turn.revert {id, request}`：

1. 要求该对话没有运行中的回合。同一项目有其他回合在运行时拒绝，提示稍后再试。
2. 先做一次快照，作为撤销前的状态（`kind = revert`，`before` 为当前工作区），然后对每个在 `before → after` 中有改动的路径：
   - 当前文件的 hash 等于 `after` 中的 blob（或两边都不存在）：恢复为 `before` 的内容和模式。`before` 中不存在就删除；模式为 `120000` 时写符号链接，`100755` 时设置可执行位。
   - 否则视为冲突，跳过。
3. 写文件时，按目录句柄逐级打开父目录，拒绝经由符号链接逃出项目的路径（照 `Research.swift` 的做法）。
4. 撤销后再做一次 `after` 快照，并把撤销记成一个 `kind = revert` 的检查点。它可以用同样的方法再撤销。
5. 返回 `{restored: [path], conflicts: [path]}`，并在原回合写一条 `runtime` 事件 `reverted by <checkpoint>`。

### 3.4 协议

| 方法 | 参数 | 返回 |
|---|---|---|
| `turn.changes` | `id`，可选 `path` | `TurnChanges {turn, files: [FileChange {path, oldPath?, status, additions, deletions, binary}], overlap}`。带 `path` 时只返回该文件的 `patch`，单文件上限 512 KB，超出时返回 `tooLarge` |
| `turn.revert` | `id`、`request` | `RevertResult {checkpoint, restored, conflicts}`，走 `receipts` 幂等 |

- 握手能力加入 `checkpoint`。
- `Turn` 新增可选字段 `changes: ChangeSummary? {files, additions, deletions, overlap}`，由 `turnSlice` 连接 `checkpoints` 读取。回合卡片不需要额外请求。

### 3.5 界面

- **`DiffView.swift`（新建）**：
  - 从 `AnswerText` 拆出 `DiffLine` 的着色规则，`CodeBlock` 继续用它。
  - 新视图按 hunk 显示新旧两列行号，可以点选或按住 Shift 选中一段行，选中后弹出评论框。
- **`ChangesView.swift`（新建）**：
  - 回合卡片的「改动 N 个文件」按钮打开右侧面板，与 Research 的源码面板布局相同。
  - 左侧是文件列表，显示状态和 +/− 数；右侧是 `DiffView`，按需请求单个文件的 `patch`。
  - 底部：「撤销本回合」（先弹出确认，列出将恢复的文件）和「把 N 条评论放进输入框」。
- **评论格式**：放进对应对话的 `draft`，不自动发送：

```
请根据以下评审意见修改：

1. src/Core/LoomCore/Store.swift:42-45
   > 选中的原文（最多 8 行）
   评论内容
```

  新增行和上下文行用新文件的行号；删除的行用旧文件的行号，并注明「已删除的行」。
- **冲突**：撤销结果中有冲突时，面板顶部列出冲突文件，并说明「这些文件在回合结束后又被修改过，未恢复」。

### 3.6 CLI

- `loom chat changes <conversation> [--turn <id>] [--patch <path>] [--json]`
- `loom chat revert <turn> [--yes]`：不带 `--yes` 时只列出将恢复和会冲突的文件，不执行。

## 4. 任务

| # | 结果 | 位置 | 依赖 | 验证 |
|---|---|---|---|---|
| 1 | `Git.swift`：选择可执行文件、受限运行、仓库检测 | `src/Core/LoomCore/Git.swift` | — | 新增 `GitTests`：临时目录 `git init`；没有 git 时返回「不支持」 |
| 2 | 私有快照库：创建、alternates、长期 index、大文件跳过、LFS 参数、写树和引用、保留与 gc | `Git.swift`（或新建 `Checkpoints.swift`） | 1 | 测试：快照后，用户仓库的 `.git` 目录除访问时间外不变（对比文件列表与内容 hash）；`.gitignore` 生效；6 MB 未跟踪文件被跳过 |
| 3 | `checkpoints` 表与迁移；接入 Service 的回合开始和结束；`overlap`；`Turn.changes` | `Store.swift`、`Service.swift` | 2 | 用 fixture Agent 跑一个会写文件的回合（扩展 `Fixtures/codex` 或 `claude` 增加写文件模式），断言改动统计 |
| 4 | `turn.changes`、`turn.revert`，撤销算法与路径安全 | `DaemonHost.swift`、`DaemonClient.swift`、`Checkpoints.swift` | 3 | 测试：正常撤销；回合后再改的文件被列为冲突；新增文件被删除；删除的文件被恢复；符号链接和可执行位；`../` 与符号链接父目录被拒绝；撤销后再撤销 |
| 5 | CLI `changes`、`revert` | `src/macOS/CLI/main.swift` | 4 | `scripts/smoke.py` 增加一次写文件、查看改动、撤销 |
| 6 | `DiffView`（行号、选择、评论框），从 `AnswerText` 拆出 `DiffLine` | 新建 `src/macOS/App/DiffView.swift`；`AnswerText.swift` | — | 现有 Markdown diff 显示不变（截图对比） |
| 7 | `ChangesView` 面板、回合卡片按钮、撤销确认与结果、评论写入草稿 | 新建 `src/macOS/App/ChangesView.swift`；`ConversationView.swift`、`Workspace.swift` | 4、6 | UI 测试：打开面板、选两行、写评论、确认草稿内容（标识 `turn-changes`、`diff-line-<n>`、`changes-revert`）；截图 `.designs/turn-changes/` |
| 8 | 真实回合验收 | — | 7 | Codex 与 Claude 各在一个临时 git 仓库副本里改两个文件，查看、评论、撤销；记录耗时（大仓库快照时间）与限制 |
| 9 | 文档 | `docs/architecture/runtime.md`（方法、快照流程）、`data.md`（`checkpoints` 表、`checkpoints/` 目录）、`macos-app.md`（新视图） | 全部 | 链接检查 |

任务 1–5（LoomCore 与 CLI）和任务 6（纯界面）可以并行。新增 App 文件后在 `src/macOS` 运行 `xcodegen generate`。每个任务完成后运行 `swift test`、`swift build`、`scripts/debug.sh build`。测试一律在临时 `LOOM_DATA_DIR` 和临时 git 仓库中进行，不用本项目仓库。

## 5. 风险

- **大仓库的快照耗时**：第一次快照需要计算所有文件的内容，之后靠长期 index 的文件状态缓存。任务 8 在一个大仓库（例如 1 万个文件以上）测量首次和后续的耗时。超过 10 秒的快照放弃，只记事件。
- **改动混在一起**：同一项目同时运行的回合、用户在回合期间的手动编辑，都会算进本回合的改动。用 `overlap` 标记和冲突检测降低风险；彻底的解决办法是 worktree 会话（路线图阶段四）。
- **过滤器与属性**：除 LFS 外，用户自定义的 clean 过滤器仍会运行。快照的是过滤后的内容，撤销写回的也是它，可能与工作区原始字节不同。遇到这类仓库时记事件，必要时对该项目关闭检查点。
- **撤销写错文件**：撤销只动本回合改过、且当前内容仍等于 `after` 的文件，并且撤销前先做快照，所以总能再撤回来。
- **磁盘占用**：私有库只存用户仓库中没有的对象，按 50 个回合保留，并定期 gc。设置页显示占用，并提供「清除检查点」。
- **回退**：功能限于新文件、新表和私有目录。撤销时，删除 `runtime-v2/checkpoints/` 和读取代码，不影响其他数据。

## 6. 待确认

- 保留的回合数（50）和大文件上限（5 MB）是否合适。
- 评论放进输入框（需要用户再点发送）还是直接发送。本计划取前者。

## 7. 实施记录（2026-12-14，只读部分）

按 [2026-12-14 UI 评审](../../../.designs/review-2026-12-14/README.md) P1 实施了快照、`turn.changes`、CLI `loom chat changes` 和只读改动面板；撤销、diff 行评论、保留数量与 gc、设置页占用显示仍未做。与上文设计的差异：

- 私有库命名为项目路径 SHA-256 前 12 字节，而不是项目 ID，使同一路径的重登记仍复用对象与 index。
- 没有单独的 `kind` 列：只有回合快照，撤销实施时再加。
- 快照 `git add` 超时 30 秒（上文风险写 10 秒），超时或出错只写 `runtime` 事件 `checkpoint skipped · …`，回合照常进行；大仓库耗时尚未测量（任务 8 未做）。
- 大于 5 MiB 的未跟踪文件以 `:(exclude,literal)` 排除；已跟踪的大文件照常快照。
- 只在 Chat 且为可写权限时快照；回合失败或停止也做结束快照，因为停止前可能已改动文件。
- 真实 Agent 验收（临时 `LOOM_DATA_DIR`、临时 git 项目）：Codex 问我模式通过 shell 追加 `hello.txt`、新建 `notes.md`，记录为 `M hello.txt +1 −0`、`A notes.md +1 −0`；Claude Code 在已有未提交改动的 `calc.py` 上两次编辑，分别只记 `+3 −0` 和 `+1 −1`，未计入回合前的改动。
