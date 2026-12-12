# SwiftUI 体验改进第一阶段 · Chat 核心体验

2026-12-11 · 实施中 · 核对基线 `5be7e59`。设计与目标见第 1–7 节，实际交付范围和验证结果以第 8 节为准。

2026-12-12 修订，关联[优化实施总计划](../2026-12-12/00:43-loom-optimization-roadmap.md)。将跨会话权限、审批、项目和草稿隔离提前到首批，新增任务 1b，原任务 1 记为 1a。

## 1. 用户能完成什么

用户让 Agent 修一个构建错误。Loom 依次显示它的说明、读取的文件、运行的命令和测试结果。用户向上翻看第一次失败的输出时，后续回答不会把页面拉回底部。若模型不可用，用户能换模型重试，保留失败记录和自己正在写的下一条消息。重开会话后，顺序、工具数量和执行结果与当时一致。

本阶段覆盖 Chat 的阅读、执行过程和最后一轮的失败恢复。Research 共用的滚动、工具展示和审批组件一起回归，保留只读、报告正文、引用校验和原有追问语义。

| 本阶段交付 | 留给后续阶段 |
| --- | --- |
| 回答、公开计划、工具、审批和终态按顺序显示。支持查看工具报告的局部改动 | 仓库快照、真实文件 Diff、行评论、撤销与 worktree，沿用[每回合改动计划](../2026-12-10/09:23-turn-changes-undo.md) |
| 最后一轮重试、把原问题放回输入框编辑、下轮换模型 | Queue、Steer、附件、`@` 引用、斜杠命令、改写早先回合、Fork 和侧问 |
| 当前会话审批、后台审批提示、滚动与历史加载 | 全局审批中心、常驻放行规则、全文搜索、导入、iOS 与协议包拆分 |

依据为 [ADE 调研](../../research/ade-products.md#对-loom-的启示)、[Harness 调研](../../research/harness-products.md#对-loom-的启示)和[个人 Agent 报告 §9](../../research/personal-agent-feature-report.md#9-对-loom-的启示)。优先处理每天发送消息都会遇到的问题。此处的第一阶段指 SwiftUI 体验改进，[原 ADE 路线图](../2026-12-10/08:50-ade-roadmap.md)的阶段编号保留。

## 2. 核对结果与处理

下文 Core 指 `src/Core/LoomCore/`，App 指 `src/macOS/App/`。带「复现」的三项已在临时项目副本中用合成记录验证，其他项为源码核对，尚无本轮真机性能数据。

| 问题 | 基线问题与当前对应实现 | 本阶段处理 |
| --- | --- | --- |
| Chat 点重试被拒绝（复现） | [失败卡片](../../../src/macOS/App/UsageViews.swift#L108)经 `Workspace.send` 传入 `retryOf`，[Service.swift](../../../src/Core/LoomCore/Service.swift#L66) 原先只接受 Research。与[用量与错误实施记录](../2026-12-10/09:23-usage-and-errors.md#L166)不符 | 优先修复服务端准入和界面操作，补回归测试后给原记录加更正链接 |
| 默认模型改了，原会话仍用旧模型（复现） | [Store.create](../../../src/Core/LoomCore/Store.swift#L289) 创建时保存模型，[AgentSettings.saveAgent](../../../src/Core/LoomCore/AgentSettings.swift#L104) 只改默认值，[Composer](../../../src/macOS/App/Composer.swift#L30) 只在新对话显示模型选择 | 保留默认值的作用范围，给已有会话提供显式换模入口 |
| 一次调用显示两次（复现） | [Store.turnSlice](../../../src/Core/LoomCore/Store.swift#L397) 把开始、结束两条事件都转成字符串，[ToolActivity](../../../src/macOS/App/ConversationView.swift#L206) 原先直接显示数组长度 | 按调用 ID 合并。旧版 `archive/pre-swift-rewrite-2026-12-02` 的 `src/features/chat/ToolCallCard.tsx` 可对照状态、目标、退出码与展开行为 |
| 审批可能出现在其他会话输入框上方 | [Workspace](../../../src/macOS/App/Workspace.swift#L50) 原先取全局 `pending.first`，[ComposerDock](../../../src/macOS/App/ConversationView.swift#L76) 直接展示 | 将操作绑定到当前会话、回合和审批 ID，保留菜单栏与通知入口 |
| 流式更新影响阅读 | [Workspace.followSelection](../../../src/macOS/App/Workspace.swift#L290) 忽略事件内容，每页调用 `reload()`，在主线程读取全部历史。[ScrollToBottom](../../../src/macOS/App/TranscriptScroll.swift#L20) 原先在回答或状态变化时主动滚动 | 按游标更新当前回合，用户上翻后停止跟随 |
| 长会话有重复工作 | [DaemonClient.history](../../../src/Core/LoomCore/DaemonClient.swift#L42) 循环取完所有页，[AnswerText](../../../src/macOS/App/AnswerText.swift#L11) 在视图计算中解析全文 | 先取最近一页，向上按需加载，缓存稳定内容 |

排期时按当前实现修正以下资料中的历史状态，保留调研当时的原始记录。

- [ADE 报告 §4](../../research/ade-feature-report.md#L180) 将 B3 标为完整。上述工具计数和详情缺失说明还需补齐执行过程展示。
- [ADE 报告 A13、A16](../../research/ade-feature-report.md#L202) 和[原路线图 §3](../2026-12-10/08:50-ade-roadmap.md#L51) 早于通知功能。[DaemonHost](../../../src/Core/LoomCore/DaemonHost.swift#L302) 已声明 `attention`，[Attention.swift](../../../src/macOS/App/Attention.swift) 与 [MenuBar.swift](../../../src/macOS/App/MenuBar.swift) 已有通知、角标和菜单栏，本期只验证联动。
- 同一报告 A14、A15 和原路线图 §3 的用量、错误状态也已变化。[Metrics.swift](../../../src/Core/LoomCore/Metrics.swift) 和 [UsageViews.swift](../../../src/macOS/App/UsageViews.swift) 已有回合用量与错误分类，复用这些数据和卡片，不扩展账户额度查询。
- [数据文档的事件表说明](../../architecture/data.md#L29) 原先把文本和模型列入 `events`。[Service.flush](../../../src/Core/LoomCore/Service.swift#L136) 直接写 `turns.answer` 与 `journal.textDelta`，首批实现忽略 `.model` 上报，任务 2 已将上报模型写入 `turn_attempts`。已按实际写入位置更正数据文档。

## 3. 先交付失败恢复、会话隔离与换模

### 3.1 重试和编辑

| 最后一轮状态 | 操作与结果 |
| --- | --- |
| `failed`，网络、限流、空回答、一般错误 | 显示原因和「重试」「编辑后发送」。限流时提示稍后重试，不自动循环 |
| `failed`，登录、认证、程序缺失或版本过旧 | 保留「去登录」或「检查设置」，回到原会话后仍可重试 |
| `failed`，模型不可用 | 主操作「更换模型」，确认后可用新模型重试 |
| `cancelled`、`timedOut`、`interrupted` | 保留部分回答和原因，允许手动重试或取回原问题 |
| `running`、`completed`、非最后一轮 | 不显示原样重试。运行中保留停止，历史问题可复制 |

1. 先写失败测试。沿用 `run.start` 的 `retry` 参数，服务端在取得会话租约并恢复遗留回合后重新核对会话、最后一轮 ID、状态和问题原文。保留 Research 的只读校验和 CLI 重试行为。另一客户端已开始新回合时拒绝旧操作并刷新卡片。
2. 每次用户主动重试使用新的 `request`，传输中断后重送同一请求复用原编号和参数。先查回执，连续点击只受理一次。不改写旧回合，不自动执行失败回合的撤销。可写回合提示「上次可能已经修改文件」，显示本次权限，重新走正常审批。
3. 重试时从重建上下文中排除本次被重试的失败问答，避免把同一句问题同时作为历史和当前指令。只使用可确认成功的历史，保留现有条数与字符预算。记录重试来源，连续重试也能追溯。按需重建时显示简短提示。
4. 「重试」不改当前草稿。「编辑后发送」只把原文放入当前会话草稿并聚焦。已有内容时提供追加、替换、取消，修改后按普通新消息发送。启动失败或切换会话时不得覆盖后续输入。

### 3.2 已有会话换模型

- 复用 `ComposerPickers.swift` 的模型面板，绑定当前会话的 Agent。用户选择后先在输入框显示「下轮使用 …」，允许撤销选择。运行时禁用切换。项目、Agent、全局默认模型保持不变。
- 给 `run.start` 增加可选模型变更，区分保持、指定、恢复 Agent 默认。按会话暂存选择，发送和重试共用。服务端在取得租约后校验期望的原模型、模型标识和适配器能力。用目标配置构造 `RuntimeConfiguration`，在受理回合的同一事务更新会话模型、清空不兼容的原生句柄、保存该轮请求模型和回执。受理前失败不改会话。
- 模型变化时不复用原进程或旧原生会话，按已有预算回放并提示上下文重建。模型未变时保留原生续接。历史卡片使用该轮请求模型和可选的实际报告模型，旧记录缺失时不套用当前模型。适配器不能确认切换能力时隐藏入口并解释限制。

### 3.3 会话权限、项目与草稿隔离

**权限恢复差异。** [README](../../../README.md#L77)、[权限计划](../2026-12-10/06:56-permission-modes-terminal-polish.md#L40) 和[权限菜单](../../../src/macOS/App/ComposerPickers.swift#L350) 约定「全部授权」重启后恢复「问我」。[Workspace.access](../../../src/macOS/App/Workspace.swift#L134) 原先跳过保存 Full，先选 Auto 再选 Full 时，磁盘上仍是 Auto。现已按文档约定修复，并同步更新跨会话行为说明。

| 操作 | 规则 |
| --- | --- |
| 切换权限 | Chat 按会话 ID 保存 Ask 或 Auto，按资料目录隔离。选 Full 时先将该会话的恢复值写成 Ask，Full 仅在本次启动中对该会话生效。新会话默认 Ask，旧的全局偏好不自动套用到所有项目。Research 始终只读 |
| 首次发送 | 新建页的临时权限随首条消息绑定到新会话，创建后新建页恢复 Ask。切换目标项目或 Agent 时清除临时 Full。发送前固定目标会话、项目、权限、模型、草稿版本与请求 ID，异步回调只处理原目标 |
| 新建会话 | 侧栏按钮和 ⌘N 共用同一入口。优先选用户指定的项目，其次继承当前会话项目，再取同一类型最近的有效选择。无项目 Research 保持无项目。项目已不可用时要求重新选择，禁止静默换目录 |
| 编辑草稿 | 已有对话按会话 ID，新建页按「类型、项目 ID 或无项目」保存。切换项目先保存再恢复。首发失败，若已创建会话则恢复到该会话，否则恢复到原新建页。若已有新输入，保留新输入并提供取回原文入口。本期只做进程内隔离，跨重启恢复见总计划第三阶段 |
| 处理审批 | 从全局待办中按当前会话和运行 ID 选择第一项，作答使用不可变审批 ID。终端页取消直接展示全局首张 Chat 审批卡，改为跳转到来源会话。菜单栏和通知保留按 ID 作答，已过期或已回答时刷新待办 |

在 `Workspace.refreshStatuses` 中区分握手明确不支持和临时请求失败。仅前者关闭对应入口，后者保留上次状态、提示连接异常并重试。重新连接后按新握手恢复能力，同一审批 ID 不重复提醒。

## 4. 按执行顺序构建消息流

### 4.1 数据与兼容

沿用 [RunJournal.swift](../../../src/Core/LoomCore/RunJournal.swift) 的 `(run, seq)` 排序和 [Service.swift](../../../src/Core/LoomCore/Service.swift) 的写入事务。Core 提供同一套事件合并逻辑供首次读取、断线恢复和实时增量使用。App 只持有显示所需数据。

| 拟新增类型 | 最小字段与规则 |
| --- | --- |
| `TurnBlock` | 回合 ID、首个序号、类别、内容。连续正文合并，工具、公开计划、审批、上下文重建提示形成独立块。失败、用量和复制仍在页脚只显示一次 |
| `ToolCall` | 本地调用 ID、种类、名称、目标摘要、状态、可选退出码、输入输出预览、局部改动统计、截断标记。以首次出现位置为锚，后续事件原位更新 |
| `TurnSnapshot` | 回合元数据、有序块、同一读事务内的最高已提交序号。正文只传一份，拼接后必须等于 `turns.answer` |
| `TurnAttempt` | 回合 ID、重试来源、请求模型、可选报告模型。无记录的旧回合正常读取 |

1. 保留 `turns.answer`、`Turn.tools`、`events` 和现有 CLI 输出契约。新增 `turn_attempts` 和 `turn_event_details(run, seq, version, payload)`，后者按日志主键关联结构化详情。迁移沿用 `migrateTurnMetrics` 的事务内复查方式，旧数据不强制回填。无运行日志的独立 Store 仍可读写原有字段。
2. 适配器输出结构化工具更新。写非文本块前先提交缓冲正文。工具事件写入原有短标签，由触发器产生序号，同一事务保存已脱敏的详情。公开计划仅展示协议明确提供的计划内容。审批沿用 `approvals` 及其事件，用户决定可能来自其他线程，保持现有投递顺序。终态以数据库提交为准。
3. 旧日志只有标签时，仅在能可靠识别同一调用时合并。无法识别的显示「工具活动」并省略调用次数。仅有迁移 `snapshot` 的历史显示原回答和独立活动摘要，不推断时间顺序。未知详情版本回退短标签。
4. 详情只提取允许展示的字段。命令、路径、输出和补丁在写库、发事件前统一脱敏，无法安全提取时只显示工具类型。禁止保存原始协议包、环境变量、凭据、原始 stderr 和内部推理。建议预览每次调用累计最多 4 KiB、每轮最多 256 KiB，按 UTF-8 边界截断。超限继续更新状态和计数，保留现有工具事件与回答总量限制。

### 4.2 各适配器的合并规则

| 入口 | 关联与降级 | 必测样例 |
| --- | --- | --- |
| Codex · `Adapters.swift` | 以回合内的 item ID 配对开始与完成，按类型提取命令、退出码、文件路径和局部补丁 | 两个并行命令反序完成，重复完成，取消时只收到完成 |
| Claude · `Adapters.swift` | `tool_use.id` 对应 `tool_result.tool_use_id`，保留工具名，只采集允许展示的输入和结果 | 文本与调用交错、错误结果、流式与最终文本去重 |
| 通用 ACP、OpenCode ACP · `ACP.swift` | 合并同一 `toolCallId` 的多次更新，明确区分完成与失败 | 标题变化、缺少开始、重复更新 |
| OpenCode run · `OpenCode.swift` | 允许单独的 `tool_use` 形成一张卡，无可靠 ID 时按事件序号展示独立活动 | 仅结果、无 ID、无退出码 |

调用键限定在回合和适配器尝试内，使用原始 ID 建立映射后分配本地 ID，避免截断标签碰撞。没有成功证据时显示「结果未知」。回合结束仍无结果的卡片显示「未返回结果」，停止计时。统计按唯一调用计，审批和状态更新不增加次数。

### 4.3 SwiftUI 行为

- `ConversationView.ChatTurn` 按块渲染。工具卡片默认显示动作、相对路径或命令摘要、状态和可用的耗时。运行中突出当前动作，成功后收起，失败时露出原因。用户手动展开或收起后，刷新不覆盖选择。展开区支持选择、复制和键盘操作。局部补丁标为「工具报告」，不宣称覆盖整个工作目录。
- `ComposerDock` 只展示选中会话当前回合的可操作审批。同一回合按到达顺序逐条处理并显示剩余数量。其他会话通过侧栏和菜单栏定位。历史块显示决定和投递结果，只有仍在 `permit.list` 的请求可操作。通知作答、过期或重复点击后同步撤掉按钮。
- 保留「复制回答」的纯正文语义，保持 Markdown、代码复制和链接行为。Research 的报告与源码引用继续使用完整正文，工具卡片放在原活动区，避免拆散引用。

## 5. 增量更新、阅读位置与长对话

### 5.1 协议和数据流

在 `DaemonHost.swift`、`DaemonWire.swift`、`DaemonClient.swift` 逐项增加能力检查。沿用本机协议主版本、字符串参数和 Codable 结果。新能力按交付顺序声明，不能通过忽略可选参数悄悄改变发送语义。

| 能力 | 方法 | 行为 |
| --- | --- | --- |
| `chatRetry`、`chatModel` | `run.start` | 分别启用 Chat 重试和模型变更。一次请求同时使用两项时检查两项，参数都纳入回执签名 |
| `chatTimeline` | `turn.recent(id, before?, limit?)` | 取最近一页 Chat 回合快照、下一页游标、全会话用量汇总与最近有效上下文用量。默认 8 轮，按时间正序返回。游标用上一页最早的回合 ID，服务端校验归属，解析为稳定的先后边界 |
| 同上 | `turn.snapshot(id)` | 按回合 ID 读单轮快照，首次接入运行中回合、断线校正和终态核对共用 |
| 同上 | `run.subscribe(id, afterSeq, details=1)` | 沿用每页最多 64 条的长轮询，按需返回结构化详情。无 `details` 时保持旧响应和 CLI 事件格式 |

- 在发出请求前按实际编码字节控制分页，低于 [DaemonWire](../../../src/Core/LoomCore/DaemonWire.swift#L8) 的 16 MiB 帧限制并预留封装空间。单轮过大时先省略可选预览并标示截断。仍超限时按序号和正文片段分段读取，禁止空页死循环或静默丢正文。
- 打开会话时先取最近一页。若尾轮运行中，从该轮快照的 `highSeq` 继续订阅。快照读取和最高序号必须一致，避免先读旧正文再跳过新事件。客户端持有「会话 ID、回合 ID、选中代次、最后已应用序号」。切换时取消旧订阅，晚到回调核对代次后丢弃。
- 在后台串行合并连续事件，每批只向主线程发布一次变更。重复序号忽略，跳号沿用 `DaemonClient.follow` 的有限重试，仍有缺口就重取单轮快照并替换。遇到 `snapshot` 也执行替换。结束时补读一次终态，核对正文、用量、错误与审批状态，避免重复追加尾段。
- 保留 0.5 秒的 `revision` 和 `permit.list` 轮询及客户端登记。拆分 `Workspace.reload`，用状态摘要发现 CLI 新开的回合和后台会话变化。当前回合仅增加正文时，不反复读项目、Agent 设置和整段历史。订阅失败时显示恢复状态并有限退避重连，连接故障不等于 Agent 失败。
- `UsageSummary` 改用全会话汇总，翻页不改变总数。流式用量沿用累计值语义，按回合覆盖，禁止重复累加。服务端同时检查 `Service.send`、`Store.history` 和 `RunJournal.eventPage` 的全历史读取，分别改成按请求查重、按需读取最近上下文、单轮查询。单独回归 CLI 全量历史导出。

### 5.2 智能滚动

| 场景 | 期望行为 |
| --- | --- |
| 首次进入、本人发送、点击「回到最新」 | 定位底部，开启跟随。用户主动发送只影响目标会话 |
| 跟随时新增正文、工具卡片、用量或错误 | 布局稳定后保持底部可见，合并同批滚动请求，不逐字播放动画 |
| 用户主动上翻离开底部 | 暂停跟随。新输出、结束及失败均不抢位置。显示「有新内容」或「本轮失败」入口 |
| 手动滚回底部 | 恢复跟随。初始阈值 48 pt，依据触控板与键盘测试调整。区分用户滚动和正文内部高度变化 |
| 加载更早一页、展开工具、调整窗口 | 保留首个可见块 ID 和相对偏移。历史前插不触发滚到底部，缺少锚点时退回最近可见回合 |
| 切换会话再返回 | 窗口存续期间按会话恢复跟随状态或阅读锚点。当前会话已读规则沿用原逻辑，不因阅读位置切换反复发送通知 |

滚动逻辑抽为可单测的状态转换。沿用 macOS 14 部署目标，优先复用 `ScrollViewReader`，需要精确偏移时封装 AppKit 滚动观察。保留系统文本选择、键盘翻页和辅助功能。

### 5.3 Markdown 与性能门槛

1. 把 `Markdown.parse` 移出频繁重算的视图路径。按回合、正文块和版本缓存解析结果，已完成块复用。流式尾段合并刷新，遇到未闭合代码围栏、表格和列表时保留完整语法上下文。终态校验完整渲染。缓存有容量上限，回收后可从快照重建。
2. 构造 200 轮本地样本，每轮约 4 KiB Markdown 和 3 次工具调用。尾轮再按 50 ms 间隔推送 200 批混合正文与工具事件。另测接近 2,000,000 字节的回答、长代码块和中文。用同机、同构建配置、同样本对比基线与改后结果，记录机器、系统、样本、峰值内存和耗时。
3. **必须通过**：首屏只取最近一页，加载历史不漏不重。正常流式过程调用全量 `history` 为 0 次，主线程同步历史 RPC 为 0 次。每轮正文与存储一致，反复翻页不重复计费，切换 20 次后只保留当前回合的活动订阅。
4. **初始性能目标，待基线校准**：预热后测 20 次，200 轮样本打开至首屏可读 P95 ≤ 500 ms，事件提交至可见更新 P95 ≤ 150 ms，读取旧页后阅读锚点位移 ≤ 4 pt。记录 RPC 次数、解析次数与主线程长任务。未达标时记录瓶颈和复测结果，不把目标值当作实测值。

## 6. 提交拆分与依赖

每项独立附回归用例。首批依次合入 1a、1b，再分开推进换模、消息流与滚动。等工具数据和快照接口稳定后接入增量显示。表中带「新」的文件为建议落点。

| 顺序 | 可独立验收的结果 | 主要文件 | 依赖 |
| --- | --- | --- | --- |
| 1a | Chat 重试、编辑取回、部分回答和草稿保护。先复现现有拒绝，再验证只新增一轮 | Core `Service`、`DaemonHost`、`DaemonClient`、`DaemonWire`，App `Workspace`、`ConversationView`、`UsageViews` | 无 |
| 1b | 按 §3.3 隔离权限、审批、项目和新建草稿，临时连接故障后恢复提醒 | App `Workspace`、`main`、`WorkspaceView`、`ComposerPickers`、`ConversationView`、`TerminalPage`，Core `DaemonWire` | 1a |
| 2 | 记录重试来源与每轮模型，已有 Chat 可换模重试。普通发送保持原模型 | Core `Store`、`Service`、`Runtime`、`TurnAttempt`（新），App `Composer`、`ComposerPickers`、`Workspace` | 1b |
| 3 | 定义块和工具更新、迁移详情表、补四种协议夹具。相同事件从头回放与分批合并结果一致 | Core `TurnTimeline`（新）、`Adapters`、`ACP`、`OpenCode`、`Service`、`Permissions`、`RunJournal` | 无 |
| 4 | 单轮快照、历史分页、用量汇总、带详情订阅，旧客户端可用 | Core `Store`、`Metrics`、`RunJournal`、`DaemonHost`、`DaemonClient`、`DaemonWire` | 3 |
| 5 | 事件增量更新、切换与重连，移除流式全量刷新 | App `Workspace`、`ConversationStream`（新）、`UsageViews` | 4 |
| 6 | 有序回答、工具卡片、历史审批结果，Research 报告与源码仍可对照 | App `ConversationView`、`ToolCallCard`（新）、`ResearchView`、`Workspace` | 1b、3–5 |
| 7 | 先实现暂停跟随和回到底部，再接历史前插、锚点恢复、Markdown 缓存 | App `ConversationView`、`TranscriptScroll`（新）、`AnswerText`、`ResearchView` | 基础滚动可先做，完整验收需 5、6 |
| 8 | 跨版本、真实 Agent、长对话和辅助功能验收，更新架构与实施记录 | `src/Core/Tests`、`src/macOS/UITests`、`src/TestSupport/Fixtures`、`scripts/smoke.py`、`docs/architecture/` | 1a、1b、2–7 |

## 7. 验收与回退

### 7.1 必测场景

| 层级 | 用例 | 通过条件 |
| --- | --- | --- |
| Core · 失败恢复 | 失败、取消、超时、中断、成功、运行中、旧 ID、跨会话 ID、请求重放、另一客户端抢先发送 | 只接受允许的最后一轮，重复请求返回同一回合，原记录不变。Research 仍只读 |
| Core · 模型 | 原模型不可用、选新模型、切回默认、配置校验失败、旧进程仍存活 | 受理前失败不写模型，切换后首轮使用目标配置和有界历史，其他会话不变 |
| Core · 消息流 | 第 4 节四种适配器，加入公开计划、审批、敏感字段、截断、旧库升级 | 开始与结束只计一次，顺序正确，脱敏内容不出现在新详情、日志和 RPC。缺失字段不令回合失败 |
| daemon 与 CLI | 超过 64 条事件、断线、重复页、跳号、旧快照、接近帧上限、重启后中断 | 重接后无重复正文和工具，终态唯一，旧 CLI 文本、JSON 和 Research 重试仍可用 |
| UI · 阅读 | 流式上翻、选择复制、展开工具、失败到达、加载旧页、切页再返回 | 锚点稳定，跟随时能看到失败卡。暂停时点击提示可定位最新内容。VoiceOver 可读状态，键盘可操作 |
| UI · 恢复与审批 | 带草稿重试、编辑取消、双击、两个项目同时审批、从通知作答 | 草稿保留，只启动一次，审批不会串会话，过期请求不可再次提交 |
| UI · 会话隔离 | A 会话 Auto → Full，切到同项目 B 和另一项目 C 后重启。两个项目分别写新对话草稿，切换时模拟首发失败 | B、C 权限不变，重启后 A 为 Ask。⌘N 继承当前项目，草稿各自保留，迟到回调不覆盖新输入 |
| UI · 状态恢复 | 在两个不同的待审批请求之间模拟一次状态查询失败，再重连同一服务及旧版服务 | 支持提醒的服务恢复更新，旧版正常降级，同一通知不重复，终端能跳回对应 Chat |
| UI · 共用功能 | Research 追问与引用、侧栏状态、菜单栏角标、登录终端、旧会话用量 | 原有入口可用，源码引用仍重新验证，重连不重复通知 |

建议新增 UI 标识 `turn-retry`、`turn-edit`、`tool-call-<id>`、`jump-to-latest`、`load-earlier`，保留已有 `send`、`stop`、`failure-card`、`approval-allow`、`approval-deny`、`usage-summary`。测试限定在目标回合内查找，避免依赖界面文案。

### 7.2 执行方式

在包含待验收变更的临时项目副本中运行，测试数据和 Agent 工作目录各自隔离。新增 App、UI 测试文件或修改 `project.yml` 后先生成工程，检查工程差异。以下为实施后的验收命令。

```bash
export LOOM_DATA_DIR="$(mktemp -d)"
(cd src/macOS && xcodegen generate)
swift test
swift build
scripts/debug.sh build
python3 scripts/smoke.py "$(swift build --show-bin-path)/loom"
xcodebuild -project src/macOS/LoomDesktop.xcodeproj -scheme Loom \
  -destination 'platform=macOS' -parallel-testing-enabled NO test
```

真实 Codex、Claude Code 各在独立临时样例仓库执行一次读文件、运行测试、修正并复测的任务，观察实际工具字段、滚动和重开结果。另用可用模型验证切换与续聊。OpenCode、通用 ACP 至少跑协议夹具，实际可用时补真实回合。账号、网络、权限、版本限制分别记录。夹具通过与真实回合通过分开填写。截图放 `.designs/chat-core/`，仅使用样例数据。

### 7.3 兼容与回退

- 新 App 连接旧 `loomd` 时按握手能力降级到原历史与订阅路径，隐藏不支持的重试和换模操作，允许取回原文编辑。旧 App 连接新 `loomd` 时原方法、标签和命令行输出仍可读。连接中断时重新握手，不把瞬时错误缓存为永久缺少能力。
- 详情表与回合元数据只做增量迁移，不删除旧记录。新展示异常时可以独立关闭 `chatTimeline` 并回到原正文与活动摘要。模型与重试能力可分别关闭。已受理回合仍由原服务完成，避免强制重启。
- 合入对应改动时同步更新[运行时](../../architecture/runtime.md)、[数据](../../architecture/data.md)、[macOS 客户端](../../architecture/macos-app.md)和[计划索引](../README.md)。功能完成后再更正第 2 节提到的实施记录。

## 8. 实施记录

2026-12-12 · 首批已提交（Core `0c317c9`、App `0c28f6e`）。后台重试、工具活动汇总和滚动跟随分开开发，App 统一整合发送、草稿、权限和审批。

| 范围 | 提交与证据 | 状态 |
| --- | --- | --- |
| 1a 失败恢复 | `Service`、`DaemonClient`、`DaemonWire`、`DaemonHost` 和 `ChatRetryTests`。旧后台隐藏 Chat 重试，仍可编辑原文。原回合保持不变，当前草稿有内容时可追加、替换或取消 | 重试、追加原文及草稿保护 UI 测试通过 |
| 1b 会话隔离 | `Workspace`、`Composer`、`ConversationView`、`TerminalPage` 等。重启后 Full 恢复 Ask，新对话按项目分草稿。审批按会话和回合过滤，临时状态读取失败不再永久关闭提醒 | 状态验证和跨项目草稿、权限、双会话审批 UI 测试通过 |
| 2 已有会话换模 | `ChatModelChange`、`TurnAttempt`、`Service`、`ModelChoice` 和 `Workspace`。换模与重试共用受理事务，按回合展示模型，模型变化时重建上下文 | 已实现，验收见下文 |
| 3–4 结构化事件与协议 | `ToolEvent`、`TurnSnapshot`、`TimelineClient` 和 `RunJournal`。结构化详情按日志序号提交，旧记录保留短标签。 | 已实现，含分页、用量汇总和断线校正 |
| 5–7 增量显示、交互与性能 | `TranscriptScroll` 实现上翻暂停、回到底部和主动发送恢复。Chat 交错展示工具与正文，Research 保留完整报告。新后台按页增量更新并在结束时核对单轮快照 | 5–6 已实现，7 的跨会话锚点、Markdown 缓存及性能基线待实施 |
| 8 兼容与真实 Agent | 按 Agent 分别记录 | 待验收 |

### 2026-12-12 验证

- 在临时项目副本和独立 `LOOM_DATA_DIR` 下验证。先运行新增用例复现旧版 `Retry no longer matches the last failed question`。单元测试改为在受理后、启动进程前取消，进程间重试由 P2 协议测试覆盖。
- `swift test` 最终 51 项，50 通过，1 项可选的本机 Claude 模拟网关测试按配置跳过。首次并发构建期间 `PipeInboxTests` 超时，随后两次完整测试均通过该用例。未放宽断言或超时。
- `swift build`、`scripts/debug.sh build`、`xcodebuild build-for-testing` 通过。已在 `src/macOS` 运行 `xcodegen generate`。
- `python3 scripts/smoke.py "$(swift build --show-bin-path)/loom"` 和 `python3 scripts/p2-acceptance.py "$(swift build --show-bin-path)/loom"` 通过。P2 新增离线 Claude 重试、丢回执重发、拒绝变更原文及过期重试。一次 8 客户端冷启动遇到资料目录权限检查失败，改用 `mkdir(0700)` 创建末级目录并保留属主、类型和权限检查，新增并发与不安全路径回归测试，独立重复运行 3 次均通过。
- 临时验证程序以真实 `Workspace`、本机 `loomd`、离线 Claude 和通知替身验证项目继承、草稿隔离、重新创建 Workspace 后权限恢复、双会话审批、重试保留草稿和工具计数。滚动状态单独验证 7 个条件，未验证真实窗口的几何变化。
- 前两次 UI 测试在启动应用前报 `Timed out while enabling automation mode`。随后在临时项目副本上复测，`UsageTests.testChatRetryAndEditProtectDraft` 和 `WorkspaceTests.testProjectDraftsAccessAndConcurrentApprovals` 均通过。此次只运行这两项 UI 测试。尚未进行真实 Codex、Claude 或 ACP 账号测试，未判断账号与网络可用性。旧版后台混用也待实测。
- 合入时复核了 Swift 和 macOS 构建、CLI 冒烟和 P2 协议测试，均通过。并行构建时 `PipeInboxTests` 再次超时。保留原有断言和 5 秒超时，全量复跑 50 项通过、1 项可选跳过，单独复跑该用例也通过。

### 2026-12-12 任务 2 验收

- 在项目副本和独立 `LOOM_DATA_DIR` 运行 `swift test`，54 项中 53 项通过，可选的已安装 Claude 模拟网关用例按配置跳过。`swift build`、`scripts/debug.sh build`、CLI 冒烟、P2 和 P4 离线验收通过。覆盖原模型过期、回执写入回滚、换模重试、进程复用和切回默认等场景。
- 新客户端连接上一版 `628f556` 的 `loomd`，换模请求在发出前被拒绝，普通发送与旧历史解码通过。临时程序用真实 Workspace、独立后台、离线 Claude 和通知替身，验证跨会话选择与草稿、撤销、换模重试及切回默认。
- 新增 `UsageTests.testSwitchModelOnRetryKeepsDraftAndOtherChat`。本机 XCUITest 初始化自动化超时，重试时测试连接中断，停止了卡住的运行。另以独立资料目录和测试包标识启动 SwiftUI 窗口，用离线 Claude 复现模型不可用。从失败卡选择模型，撤销后从输入框选择 sonnet 并重试。核对历史、重建提示、草稿与数据库中的重试来源，均符合预期。截图保存在本机 `.designs/chat-core/model-retry-20261212.png`。
- 本批未使用真实 Agent 账号，不判断账号、网络或模型访问权限。自定义 ACP 暂不提供已有会话换模。

### 2026-12-12 任务 3–6 验收

- 独立项目副本和临时 `LOOM_DATA_DIR` 下，`swift test` 59 项中 58 项通过，1 项已安装 Claude 模拟网关测试按配置跳过。`swift build`、`scripts/debug.sh build`、`xcodebuild build-for-testing`、CLI 冒烟、P1–P4 离线验收通过。
- `TimelineTests` 覆盖 200 轮分页与用量、跨 64 条事件的增量合并、跳号、重复结果、乱序结束、缺失 ID、无结果中断、敏感输入、UTF-8 预算、迁移和未知版本回退。高转义率大回答通过分段编码、校验和拼接测试。P2 经实际 socket 对照新旧订阅、CLI 读取和后台重启后的快照。
- 临时程序用真实 Workspace、独立后台和离线 Claude 验证运行中卡片、终态替换、翻页、20 次切换和 CLI 续聊。分别连接本批后台和旧版 `628f556`，后者使用旧历史接口。未使用真实模型账号，不判断账号、网络和模型访问权限。
- 本机 XCUITest 在启用自动化时超时，新增 `UsageTests.testOrderedToolCardsAndHistoryReload` 编译通过，未能由 XCTest 执行。另起隔离测试窗口实际验证卡片、展开命令及加载早期消息。五条工具事件形成两张卡片，十轮会话上翻加载后仍显示原第 3 轮，前后均显示 9.5k tokens。本机截图在 `.designs/chat-core/timeline-cards-20261212.png` 和 `.designs/chat-core/timeline-history-20261212.png`。
- 实现取舍与 §5.1 的初稿有一处不同。超大单轮直接对完整编码分段并校验摘要，保留允许展示的预览。任务 7 的精确滚动偏移、跨会话阅读恢复、Markdown 缓存和延迟基线仍待实施，本次 200 轮测试只验证正确性。
