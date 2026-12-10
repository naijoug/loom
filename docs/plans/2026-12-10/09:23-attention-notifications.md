# 注意力状态、系统通知与菜单栏

2026-12-10 · 已实施，未提交（见第 7 节）。对应 [ADE 路线图](08:50-ade-roadmap.md) 的 1.1–1.3（A13、A16）。三份优先计划中的第一份，另外两份是 [用量与错误归类](09:23-usage-and-errors.md) 和 [每回合改动与撤销](09:23-turn-changes-undo.md)。

## 1. 目标

用户离开窗口或切换到别的对话时，Loom 主动告诉用户哪里需要处理。

成功标准：

1. 状态在 `loomd` 中计算，一个新方法返回所有对话的状态，App 与 `loom` CLI 结果一致。状态包括待审批、失败、运行中、完成未读、空闲。
2. 以下情况发送系统通知：等待审批、回合完成、回合失败。点击通知打开对应对话，审批通知可以直接允许或拒绝。
3. Dock 角标显示待审批数。
4. 侧栏按状态排序并显示状态点，CLI 发起的回合也能显示。
5. 可选的菜单栏图标列出待审批和运行中的回合，可以在菜单里作答。

不在范围内：App 未运行时的通知（需要 `loomd` 发通知，以后随 iOS 推送一起考虑）、声音自定义、按项目的通知规则。

## 2. 现状（已核实）

- **状态**：
  - `turns.status` 取值包括 `running`、`completed`、`failed`、`cancelled`、`timedOut`、`interrupted`（`src/Core/LoomCore/Service.swift:198-227`）。
  - 表中没有时间字段，按 `rowid` 排序。
  - `Store.conversations(_:)` 按 `rowid DESC` 返回，不带任何运行状态（`Store.swift:333`）。
- **审批**：
  - 进行中的审批只存在于 `loomd` 内存中的 `PermissionBroker.pending`（`Permissions.swift:33`）。
  - `PermissionRequest` 带有 `conversation` 和 `runID`。
  - `permit.list` 直接返回它（`DaemonHost.swift:193`）。
- **App 轮询**（`src/macOS/App/Workspace.swift:139-156`）：
  - 每 0.5 秒请求 `revision` 和 `pending(client:)`，只取 `pending.first` 显示在当前页。
  - `revision` 变化时 `reload()` 重新读取当前类型的对话和所选对话的回合。
- **运行中标记**：
  - `Workspace.active` 只记录本窗口发出的回合（`Workspace.swift:260-283`），CLI 发起的回合在侧栏不显示运行中。
  - 侧栏在 `WorkspaceView.swift:245-255` 用 `RunningDots` 显示这个标记。
- **其他**：
  - 没有 `UNUserNotificationCenter`、`MenuBarExtra`、`dockTile`、`NSApplicationDelegateAdaptor`。
  - App 入口在 `src/macOS/App/main.swift`，只有一个 `Window` 场景。
- **测试与能力**：
  - `StoreTests` 直接构造 `Store`，可以覆盖状态推导。
  - 客户端用 `connect(requiring:)` 校验能力（`DaemonWire.swift:131`），缺少能力时报错。

## 3. 设计

### 3.1 状态模型（LoomCore）

```swift
public enum Attention: String, Codable { case approval, failed, running, unread, idle }
public struct ConversationStatus: Codable, Equatable {
  public let id: String
  public let kind: Kind
  public let attention: Attention
  public let approvals: Int      // 该对话待审批数
  public let lastTurn: String?   // 最后一回合 ID
  public let activity: Int       // 最后一回合的 rowid，用作「最近活动」排序
}
```

推导规则，按优先级取第一个成立的：

| 状态 | 条件 |
|---|---|
| `approval` | `broker.pending` 中有该对话的请求 |
| `running` | 最后一回合 `status = running` |
| `failed` | 最后一回合为 `failed`、`timedOut` 或 `interrupted`，且未读 |
| `unread` | 最后一回合为 `completed`，且未读 |
| `idle` | 其他情况，包括 `cancelled`（用户自己停的） |

- 「未读」：新表 `reads(conversation TEXT PRIMARY KEY REFERENCES conversations(id), turn TEXT NOT NULL)` 记录用户最后看过的回合，`lastTurn != reads.turn` 即未读。
- 用一条 SQL 查出每个对话的最后一回合（`MAX(rowid)` 子查询）并左连接 `reads`，再在 Swift 中合并 `broker.pending`。
- 迁移：`reads` 表按 `migrateResearchRequests` 的写法检测，然后在事务中创建。
- 已有用户第一次升级时，把所有对话标为已读，避免侧栏一次出现几十个「未读」：建表的同一事务中写入每个对话的最后一回合。

### 3.2 协议

| 方法 | 参数 | 返回 | 说明 |
|---|---|---|---|
| `conversation.status` | `kind`（可选） | `[ConversationStatus]` | 只读。`kind` 为空时返回两类，供 Dock 角标和菜单栏使用 |
| `conversation.read` | `id`、`turn`、`request` | `{}` | 写操作，走 `receipts` 幂等；只前进不后退（`turn` 的 rowid 小于已记录的回合时忽略） |

- 握手能力加入 `attention`。
- `conversation.list` 不改，旧客户端不受影响。
- App 遇到旧版 `loomd` 缺少此能力时，回退到现在的行为（只有本窗口的运行标记，没有通知）。

### 3.3 App

- **`Attention.swift`（新建）**：`AttentionCenter` 持有上一次的状态表，`update(_ statuses:)` 比较新旧状态，产生事件：
  - `→ approval`：通知「需要审批」，附工具名和对话标题，带「允许」「拒绝」两个按钮（`UNNotificationCategory`）。
  - `running → unread`：通知「已完成」。
  - `running → failed`：通知「失败」，附 `turn.detail`。
  - 当前正在看的对话且窗口在前台时不发通知。
  - App 刚启动的第一次比较不发通知，只建立基线。
- **`Workspace.swift`**：
  - 轮询时把 `revision` 和 `pending` 两个请求改为一个 `conversation.status`，加上已有的 `pending`（全部，不只第一个）。
  - 结果交给 `AttentionCenter`，并更新 `@Published var statuses: [String: ConversationStatus]`。
  - 打开对话或对话最后一回合变化且该对话可见时，调用 `conversation.read`。
- **Dock 角标**：`NSApp.dockTile.badgeLabel = pending.count > 0 ? "\(pending.count)" : nil`。
- **通知回调**：
  - 在 `main.swift` 用 `@NSApplicationDelegateAdaptor` 挂一个 `AppDelegate`，实现 `UNUserNotificationCenterDelegate`。
  - 点击通知时切到对应类型并 `select(id)`。
  - 「允许」「拒绝」按钮调用 `Workspace.answer(_:allow:)`。
  - 通知的 `userInfo` 只放对话 ID 和审批 ID，不放问题、命令等内容。
- **侧栏**（`WorkspaceView.swift`）：
  - 组内排序：`approval` → `failed` → `running` → `unread` → `idle`，同一状态按 `activity` 降序。
  - 行尾状态点：审批用警示色，失败用错误色，运行中沿用 `RunningDots`，未读用小圆点。
  - `Workspace.active` 只保留为「已点击发送、尚未拿到 run ID」的瞬时状态。
- **菜单栏**：
  - `main.swift` 增加 `MenuBarExtra(isInserted:)`，样式 `.window`。
  - 内容分「待审批」和「运行中」两组，每条可以点开对话，审批条目带允许和拒绝。
  - 显示方式由设置决定：始终、有活动时（默认）、关闭。
- **设置页**（`SettingsPage.swift`）新增「通知」一节：
  - 审批（默认开）、完成（默认关）、失败（默认开）。
  - 菜单栏图标的三个选项。
  - 一行说明：Loom 关闭时不会通知。
  - 第一次打开任一开关时请求通知权限；被拒绝时显示「在系统设置中打开」按钮。

### 3.4 CLI

- `loom chat list`、`loom research list` 增加状态列（`--json` 输出 `ConversationStatus`）。
- 新增 `loom status`：列出所有待审批和运行中的对话，退出码 0。脚本可以用它轮询。

## 4. 任务

| # | 结果 | 位置 | 依赖 | 验证 |
|---|---|---|---|---|
| 1 | `Attention`、`ConversationStatus`、`reads` 表与迁移、`Store.statuses(kind:pending:)`、`Store.markRead` | `src/Core/LoomCore/Store.swift`（或新建 `Attention.swift`） | — | `StoreTests` 新增：五种状态、优先级、只前进的已读、旧库升级后全部已读 |
| 2 | `conversation.status`、`conversation.read` 方法与 `attention` 能力；`DaemonClient.statuses()`、`markRead` | `DaemonHost.swift`、`DaemonClient.swift` | 1 | 用 `Store` 加一个假 broker 请求做方法级测试；`hello` 能力列表断言 |
| 3 | CLI 状态列与 `loom status` | `src/macOS/CLI/main.swift` | 2 | `scripts/smoke.py` 增加一次 `loom status --json` 解析 |
| 4 | `Workspace` 改用状态轮询，并标记已读 | `src/macOS/App/Workspace.swift` | 2 | 手动：在 CLI 发起回合，侧栏显示运行中 |
| 5 | 侧栏排序与状态点 | `WorkspaceView.swift` | 4 | UI 测试：用 fixture 制造一个失败回合，断言它排在组首（标识 `sidebar-status-<id>`） |
| 6 | `AttentionCenter`、通知、Dock 角标、`AppDelegate` | 新建 `src/macOS/App/Attention.swift`；`main.swift` | 4 | 单元测试覆盖状态到通知事件的映射（纯函数，放在 App target 或抽到 LoomCore）；真实回合触发一次审批，截图通知 |
| 7 | 菜单栏 | `main.swift`、新建 `src/macOS/App/MenuBar.swift` | 6 | 手动：菜单中允许一次审批，回合继续 |
| 8 | 设置页「通知」一节 | `SettingsPage.swift` | 6、7 | 截图 |
| 9 | 文档 | `docs/architecture/runtime.md`（方法一览）、`data.md`（`reads` 表）、`macos-app.md`（新文件、菜单栏） | 全部 | 链接检查 |

新增 App 文件后在 `src/macOS` 运行 `xcodegen generate`。每个任务完成后运行 `swift test`、`swift build`、`scripts/debug.sh build`；截图放 `.designs/attention/`。

## 5. 风险

- **临时签名的通知权限**：`scripts/debug.sh` 构建和临时签名的安装版可能无法注册通知（bundle 未签名或 ID 变化时，系统会拒绝或每次重新询问）。第 6 项先在 `/Applications` 的 Release 构建上验证；如果拒绝，设置页显示原因，功能退化为角标和侧栏。
- **轮询开销**：`conversation.status` 每 0.5 秒对所有对话做一次聚合查询。对话多时，改为只在 `revision` 变化时查询，`pending` 继续每次查询（它在内存中，开销很小）。
- **已读的语义**：CLI 的 `chat show` 不自动标记已读，只有 App 中实际可见才算，避免脚本把通知「吃掉」。
- **回退**：功能集中在新方法和新文件中。撤销时，删除 `reads` 表不影响其他表，App 回退到 `active` 标记。

## 6. 待确认

- 「完成」通知默认关闭是否合适（Morph Code 默认开，频繁使用时会很吵）。
- 菜单栏默认「有活动时」还是「关闭」。

## 7. 实施记录

2026-12-10 实施。与第 3、4 节的差异：

- **`conversation.read` 不走 `receipts`**：它本身幂等且只前进，按 `request` 记回执会让 `receipts` 随浏览无限增长。因此参数只有 `id`、`turn`，返回 `true`。
- **轮询**：保留 `revision` 和 `pending` 两个请求；只在版本号或审批列表变化时读 `conversation.status`。`markRead` 会改变版本号，因此已读后侧栏随即刷新。
- **CLI**：`chat list`、`research list` 的文本输出加状态列；`--json` 仍输出原来的 `Conversation`，避免破坏现有脚本，结构化状态用 `loom status --json`。`loom status` 列出所有非 `idle` 的对话（含失败和未读），不只审批和运行中。
- **通知事件**：状态比较抽成纯函数 `AttentionAlert.changes`，放在 LoomCore 并有单元测试。不在上次结果里的对话按 `idle` 处理，所以别的客户端发起、已经结束的回合也会提醒。同一对话审批数增加时再次提醒。审批被别处答复后，撤回对应通知。
- **菜单栏**：不分「待审批」「运行中」两组，而是按关注状态排序成一个列表，审批条目下列出工具与参数，并附允许和拒绝按钮。
- **App 回退**：`conversation.status` 失败时视为旧版 `loomd`，清空状态，侧栏回到 `active` 标记。

验证：

- `swift test` 全部通过，新增 `AttentionTests`（状态推导、已读、升级种子、回收）和 `AttentionAlertTests`（提醒与静默的转换）。
- `scripts/smoke.py` 新增断言：超时回合在 `loom status --json` 中为 `failed`，`chat list` 显示状态列。
- `swift build`、`scripts/debug.sh build` 通过。
- 截图：`.designs/attention/sidebar-states.png`（运行中、未读，以及窗口在前台时自动记为已读的失败会话）、`sidebar-sorted.png`（后台完成的回合以未读排在运行中之后）。
- 未做：任务 2 的方法级单元测试（改由 smoke 走真实 `loomd` 覆盖）；任务 5 的 UI 测试；真实通知弹出与菜单栏审批的人工验收，临时签名构建的通知权限见第 5 节。
