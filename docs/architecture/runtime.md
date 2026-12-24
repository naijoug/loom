# 运行时：协议、回合与 Agent

## 本机协议

- **传输**：`/tmp/loom-<uid>/<sha256(资料目录)前 16 字节>.sock`，目录权限 0700。帧为 JSON-RPC 2.0，单帧上限 16 MiB。实现见 [DaemonWire.swift](../../src/Core/LoomCore/Daemon/DaemonWire.swift)（客户端 `LocalSocket`、`DaemonClient`）与 [DaemonHost.swift](../../src/Core/LoomCore/Daemon/DaemonHost.swift)（服务端）。
- **握手**：每个连接先发 `hello {major:"1", frameLimit, version, build}`；服务端返回主版本、资料目录、协商后的帧上限、自身的 `version`、`build` 和能力列表（`subscribe`、`approve`、`stop`、`terminal`、`acp`、`attention`、`chatRetry`、`chatModel`、`chatTimeline`、`chatQueue`、`approveSession`、`checkpoint`、`restartWhenIdle`、`providers`、`agentResources`、`steer`、`bot`、`conversationManage`、`revert`、`projectChanges`、`projectChecks`、`worktrees`、`library`、`tasks`）。只有 `major` 不同才拒绝连接；`version`、`build` 用于显示和升级后切换，旧版 `loomd` 不返回这两个字段。资料目录不一致或缺少所需能力（`terminal.*` 需要 `terminal`，`acp.*` 需要 `acp`，`conversation.status` 和 `conversation.read` 需要 `attention`，Chat 重试需要 `chatRetry`，Chat 换模需要 `chatModel`，分页快照与详情订阅需要 `chatTimeline`，`queue.*` 需要 `chatQueue`，`permit.answer` 带 `remember=1` 需要 `approveSession`，`turn.changes` 需要 `checkpoint`，`provider.*` 与 Loom Agent 的模型列表需要 `providers`，对话管理与搜索需要 `conversationManage`，`turn.revert` 需要 `revert`，`project.changes`、`project.commit` 需要 `projectChanges`，`project.checks*`、`check.*` 需要 `projectChecks`，`worktree.*` 需要 `worktrees`，`library.*` 需要 `library`，`task.*`、`plan.*` 需要 `tasks`）时客户端报错，并提示重启旧版 `loomd`。
- **一连接一请求**：握手后只处理一个请求，慢读者只占用自己的 socket 线程。订阅使用持久游标加有界长轮询（`run.subscribe {id, afterSeq}` 返回一页事件）。
- **幂等**：写操作带 `request` 编号。`loomd` 在 `receipts` 表中按方法与编号记录参数签名（SHA-256）和结果；同编号同参数的重试取回原结果，参数不同则拒绝。`run.start` 的回执在回合被受理时写入，客户端断线重试不会重复启动 Agent。
- **关注状态**：`conversation.status {kind?}` 为每个会话给出一个关注状态，优先级为 `approval`（有待答审批）> `failed`（最近回合失败、超时或中断且未读）> `running` > `unread`（最近回合完成且未读）> `idle`，见 [Attention.swift](../../src/Core/LoomCore/Conversations/Attention.swift)。查询时顺带回收无人持有的运行中回合。`conversation.read {id, turn}` 记录已读位置：运行中的回合不记录，位置只前进不后退。它天然幂等，因此不带 `request`、不写 `receipts`。
- **环境**：请求可附带客户端的 `LaunchEnvironment` 快照（登录 shell 环境）。服务端只用于本次调用，不落盘。

### 方法一览

| 分组 | 方法 |
| --- | --- |
| 会话与回合 | `project.list` `project.add` `conversation.list` `conversation.get` `conversation.new` `conversation.status` `conversation.read` `research.new` `turn.recent` `turn.snapshot` `turn.list` `turn.logs` `turn.changes` `revision` |
| 对话管理 | `conversation.rename` `conversation.mark`（置顶、归档） `conversation.delete` `conversation.search`（能力 `conversationManage`） |
| 审阅 | `turn.revert`（能力 `revert`） `project.changes` `project.commit`（能力 `projectChanges`） |
| 项目检查 | `project.checks` `project.checks.save` `check.start` `check.stop` `check.get` `check.list` `check.latest`（能力 `projectChecks`） |
| Worktree | `worktree.list` `worktree.branches` `worktree.create` `worktree.open` `worktree.remove` `worktree.restore` `worktree.merge`（能力 `worktrees`） |
| 运行 | `run.start` `run.subscribe` `run.stop` `run.steer`（能力 `steer`，仅 Loom Agent） |
| 排队 | `queue.list` `queue.enqueue` `queue.update` `queue.cancel` `queue.resume` |
| 审批 | `permit.list` `permit.answer` |
| Research | `research.citations` `research.source` |
| 资料库 | `library.list` `library.get` `library.note`（能力 `library`，只读） |
| 计划 | `task.list` `task.add` `task.update` `task.link` `task.unlink` `task.delete` `plan.list` `plan.read`（能力 `tasks`） |
| Agent 设置 | `agent.list` `agent.save` `agent.doctor` `agent.testModel` `agent.models` `acp.discover` `acp.register` `acp.models` `acp.backend` |
| 模型服务商 | `provider.list` `provider.save` `provider.delete` `provider.test` `provider.models`（能力 `providers`） |
| Skill 与模板 | `resource.list` `resource.create` `resource.import` `resource.remove`（能力 `agentResources`） |
| Loom Bot | `bot.list` `bot.open` `bot.save` `bot.file.get` `bot.file.set` `bot.task.list` `bot.task.save` `bot.task.delete` `bot.task.run`（能力 `bot`） |
| 终端 | `terminal.new` `terminal.list` `terminal.attach` `terminal.detach` `terminal.read` `terminal.input` `terminal.resize` `terminal.stop` `terminal.hook.get` `terminal.hook.set` `terminal.hook.report` |
| 诊断与升级 | `runtime.info`（含 `version`、`build`）`runtime.restartWhenIdle` |

### Worktree

实现见 [Worktrees.swift](../../src/Core/LoomCore/Projects/Worktrees.swift) 与 [DaemonHost+Worktrees.swift](../../src/Core/LoomCore/Daemon/DaemonHost+Worktrees.swift)。

- **一个 Worktree 就是一个项目**：它有自己的 `projects` 行，`worktrees` 表记录它来自哪个项目。回合、检查点、撤销、未提交改动和提交因此不需要区分。检查命令的设置跟随来源项目。
- **位置与分支**：新建在 `~/.loom/worktrees/<项目>/<名称>`；资料目录被 `LOOM_DATA_DIR` 覆盖时改放资料目录内。新分支默认叫 `loom/<名称>`，起点默认为当前分支。`.worktreeinclude` 列出的忽略文件会复制过去。
- **合并**：把 Worktree 的提交合并到起点分支所在的目录。Worktree 里有未提交改动时拒绝。有冲突时中止合并、返回冲突文件，两边保持原样。
- **移除**：默认保留分支和对话，之后可恢复。未提交的文件或未合并的提交需要 `force`。连分支一起删除后标为 `gone`，对话只能查看。
- **占用**：有回合、检查或终端在里面运行时，拒绝移除与合并。
- 当前分支由 `GitHead` 直接读取 `.git`，不启动 git 进程，App 每约 3 秒刷新一次。

### Research 与资料库

- **研究方式**（[ResearchBrief.swift](../../src/Core/LoomCore/Research/ResearchBrief.swift)）：是否先列计划、结果是报告还是产品对比、资料来源与限定网站。它以可读的几行文字附在问题后面，不另存字段，所以重试、编辑和 CLI 都沿用同一份。后台从问题里解析出来，写进给 Agent 的要求；对话标题只取问题本身。
- **先列计划**：第一回合只输出计划。用户点「按计划开始」后，下一回合去掉这一项再执行。
- **资料库格式**（[Library.swift](../../src/Core/LoomCore/Research/Library.swift)，说明见[调研报告](../research/research-tools-report.md#5-资料库格式)）：`loom-library/1` JSON，含产品、标签、功能分组，以及每个产品对每个功能的状态、做法和出处。
- **两个来源**（[LibraryStore.swift](../../src/Core/LoomCore/Research/LibraryStore.swift)）：项目 `docs/`、`research/` 下的 `*.library.json`，以及 Research 回答里的 `loom-library` 代码块。后者按回合读取，不复制一份。格式有误的文件仍会列出并说明原因。
- **读取范围**：笔记与报告只能是同一项目里的 Markdown，路径由 [ProjectFiles.swift](../../src/Core/LoomCore/Projects/ProjectFiles.swift) 按目录句柄逐级打开，不跟随符号链接，也不能离开项目。

### 计划

- **任务**（[PlanTask.swift](../../src/Core/LoomCore/Planning/PlanTask.swift)）：库里只存 `todo`、`doing`、`done`。关联的对话都已结束且至少有一个回合时，读取时显示为 `review`；再次运行会回到 `doing`。关联第一个对话时自动从 `todo` 变为 `doing`，标为完成只由用户或 CLI 操作。App 的「开始」只填好草稿；CLI 的 `loom task start` 会新建并关联对话，然后立即运行。
- **计划文档**（[PlanDocument.swift](../../src/Core/LoomCore/Planning/PlanDocument.swift)）：只读项目内的 Markdown，不缓存、不改写。进度来自 `- [ ]` 复选项，跳过代码块。

## 一次回合

```mermaid
sequenceDiagram
  participant C as App / CLI
  participant H as loomd (DaemonHost)
  participant S as Store.send
  participant A as AgentCall
  participant P as Agent 子进程
  C->>H: run.start {conversation, question, request, access, timeout}
  H->>H: 查 receipts；登记 Cancellation
  H->>S: 工作线程执行
  S->>S: 取 SQLite 回合租约，写 started
  H-->>C: 返回 run ID（受理即返回）
  S->>A: execute(session)
  A->>P: stdio JSON / ACP / PTY
  P-->>A: 流式输出、工具调用、审批请求
  A->>S: publish(Update) → events 表
  C->>H: run.subscribe {id, afterSeq}
  H-->>C: 已提交事件页
  S->>S: 写终态（done / failed / cancelled / timeout / interrupted）
```

- [Service.swift](../../src/Core/LoomCore/Runtime/Service.swift) 的 `Store.send` 校验输入、获取回合租约、组装 `AgentCall`，并在结束时写终态。`loomd` 异常退出后，下次读取会把遗留的运行中回合标为 interrupted（`recoverIfAbandoned`）。
- 超时由 `run.start` 的 `timeout` 指定，默认 1 小时、最长 4 小时（[TurnLimit.swift](../../src/Core/LoomCore/Runtime/TurnLimit.swift)，排队与 bot 定时任务共用）。客户端只在用户明确指定时才发送 `timeout`。`run.stop` 触发 `Cancellation`，进程树由 `loom_supervise` 回收。
- [Transport.swift](../../src/Core/LoomCore/Agents/Process/Transport.swift) 的工作线程独占子进程管道，用 `poll` 保证静默时也能响应取消；[PipeInbox.swift](../../src/Core/LoomCore/Agents/Process/PipeInbox.swift) 并发排空 stdout / stderr，只对 stdout 施加背压。stderr 只记录分类，不保存原文（可能含凭据或提示词）。

### 用量与错误类别

- 适配器用 `Update.usage(TurnUsage)` 上报本回合的累计用量，Service 写入 `turn_metrics`（字段只覆盖本次带来的值）。回合开始和结束时间与 `turns` 的插入、终态写在同一事务里。类型与迁移在 [Metrics.swift](../../src/Core/LoomCore/Runtime/Metrics.swift)。
- **Codex**：`thread/tokenUsage/updated` 的 `total` 是整个线程的累计，`last` 是最近一次模型请求。`thread/start` 之后基线为 0，本回合用量 = `total` − 基线；`thread/resume` 之后基线未知，改为累加本回合的 `last`。`inputTokens` 已包含缓存部分。上下文取 `last.inputTokens` 与 `modelContextWindow`。基线存在 `RuntimeSession.codexTotal`，进程关闭时清空。
- **Claude**：`result.usage` 是单回合的；`total_cost_usd` 和 `modelUsage` 是进程内累计（`--resume` 时包含恢复会话的历史花费）。输入 = `input_tokens` + 缓存读 + 缓存写。费用 = 本次 `total_cost_usd` − 同一进程上一回合的值；新进程的新对话基线为 0，新进程 `--resume` 时不显示费用。上下文取最后一个 `message_start` 的输入，窗口取 `modelUsage[*].contextWindow` 的最大值。
- 错误类别：`safeDiagnostic` 把原文映射为 `Diagnostic` 中的固定英文说明（未登录、找不到 CLI、CLI 版本过旧、鉴权、额度、模型、网络、其他）。`PipeInbox` 只升级不降级：已有具体类别时，泛化的「Agent reported an error」不覆盖它。失败回合由 `ErrorKind.of(detail)` 归类后写入 `turn_metrics.errorKind`；取消、超时、中断不写。

## Agent 适配器

[AgentCall.swift](../../src/Core/LoomCore/Agents/AgentCall.swift) 按 `Agent` 分派：

| Agent | 调用方式 | 进程复用 |
| --- | --- | --- |
| Codex | `codex app-server --listen stdio://`，关闭 hooks、plugins 等；JSON-RPC `thread/start`、`thread/resume` | 是 |
| Claude Code | `claude -p --input-format stream-json --output-format stream-json`，审批走 `--permission-prompt-tool stdio` | 是 |
| OpenCode | 默认 ACP v1（[OpenCode.swift](../../src/Core/LoomCore/Agents/OpenCode.swift) 生成私有配置），可切回 `opencode run --format json` | 每回合独立进程 |
| 通用 ACP | [ACP.swift](../../src/Core/LoomCore/Agents/ACP.swift) 的 `ACPPeer`；启动器由 [ACPRegistry.swift](../../src/Core/LoomCore/Agents/ACPRegistry.swift) 发现并登记 | 兼容回合间复用 |
| Loom Agent | 不启动子进程：[LoomAgent.swift](../../src/Core/LoomCore/Agents/LoomAgent/LoomAgent.swift) 在 `loomd` 内经服务商 API 运行自己的循环（见下节） | 原生会话存文件 |

[Runtime.swift](../../src/Core/LoomCore/Runtime/Runtime.swift) 的 `AgentRuntime` 按配置（程序、工作目录、权限、模型来源）缓存空闲会话，空闲 300 秒或超过 12 个时回收；配置变化则重新建进程。进程可能由另一个线程关闭，因此退出由 `ChildExit`（启动前登记的通知）等待，不用 `Process.waitUntilExit()`。

可执行文件的发现、启用状态与模型在 [AgentSettings.swift](../../src/Core/LoomCore/Agents/AgentSettings.swift)；登录 shell 环境的读取与过滤在 [ShellEnvironment.swift](../../src/Core/LoomCore/Agents/ShellEnvironment.swift)。

## Loom Agent 与模型服务商

- **服务商**（[ModelProvider.swift](../../src/Core/LoomCore/Providers/ModelProvider.swift)）：`model_providers` 表存 ID、名称、协议、Base URL、可选环境变量名、模型列表与默认模型；Key 只在 `runtime-v2/provider-keys.json`（0600），`provider.list` 只返回 `hasKey`。凭据取用顺序：已保存的 Key → 登录 shell 快照或 `loomd` 环境中的同名变量。明文 http 只允许本机与内网地址。
- **协议**（[ModelClient.swift](../../src/Core/LoomCore/Providers/ModelClient.swift)）：`openai` 发 `<base>/chat/completions`（Bearer），`anthropic` 发 `<base>/v1/messages`（`x-api-key`）。两者都流式读 SSE（[ModelStream.swift](../../src/Core/LoomCore/Providers/ModelStream.swift)）。HTTP 错误映射为固定中文原因，上游消息截断到 240 字符且不含 Key。
- **模型**：会话 `model` 写成 `<服务商>/<模型>`；为空时取 Loom Agent 的默认模型，再取第一个有默认模型的服务商。`agent.models {agent:loom}` 列出全部组合。
- **循环**：系统提示含项目路径、可用工具和项目规则（见下文「项目规则」）。每次请求后上报累计用量；没有工具调用即结束，单回合最多 64 次请求。每次请求前估算上下文，超过「窗口 − 16384」时按 pi 的格式把切点前的消息总结成摘要（[LoomCompaction.swift](../../src/Core/LoomCore/Agents/LoomAgent/LoomCompaction.swift)），保留最近约 2 万 token；服务商报上下文超长时压缩并重试一次；`/compact [重点]` 手动压缩。工具结果按原调用 ID 回传；工具事件以 Claude 的工具名（`Read`、`LS`、`Grep`、`Edit`、`Write`、`Bash`）发出，审批详情用 Claude 的参数形状，因此 `SessionScope`、审批卡和工具分组直接复用。
- **权限**：`read` 只给 Read/LS/Grep；`ask` 中 Edit/Write/Bash 经 `PermissionBroker` 等待答复，期间照常处理取消与超时；`full` 自动允许。路径解析后必须在项目内（`full` 除外）。Bash 用 `/bin/zsh -c`，环境取 `LaunchEnvironment.child`，输出保留头尾共 30 KB。
- **Skill 与提示模板**（[LoomResources.swift](../../src/Core/LoomCore/Agents/LoomAgent/LoomResources.swift)）：按 pi 格式发现项目 `.agents/skills`（向上到仓库根）、`.loom/skills`、`<资料目录>/skills`、`~/.agents/skills` 里的 `SKILL.md`，以及项目 `.loom/prompts`、`<资料目录>/prompts` 里的模板。系统提示列出可自动使用的 skill（约 32 KB 封顶），skill 目录对 Read、LS、Grep 开放。`Store.send` 在启动前把 `/skill:name …` 和 `/模板 …` 展开后交给模型，回合仍记录原输入，并写一条 `runtime` 事件。`resource.list/create/import/remove`（能力 `agentResources`）只改资料目录下的管理目录。
- **引导**：`run.steer` 把消息放进运行中会话的收件箱；循环在一批工具执行完、下一次请求前取出，作为用户消息加入并写 `steer` 事件，回答中插入「> **引导**」引用块。模型准备结束时若还有消息就多走一步；决定结束时关闭收件箱，之后的引导被拒收，客户端改为排队。
- **续接**：回合成功后把会话（摘要、累计文件清单、切点之后的消息）写入 `runtime-v2/loom-agent/<会话 ID>.json`，ID 作为原生句柄。下一轮句柄有效时载入历史；文件缺失或配置变化时走 Loom 的有限回放。

## Loom Bot

[Bot.swift](../../src/Core/LoomCore/Bot/Bot.swift)、[BotTasks.swift](../../src/Core/LoomCore/Bot/BotTasks.swift)、[DaemonHost+Bot.swift](../../src/Core/LoomCore/Daemon/DaemonHost+Bot.swift)。设计与取舍见 [Loom Bot 计划](../plans/2026-12-15/08:30-loom-bot.md)。

- **组成**：bot 是 `bots` 表的一行（名称、引擎 `Agent`、模型、权限档、当前会话）加上工作区 `<资料目录>/bots/<id>/`。会话是普通 Chat 会话，项目就是工作区，因此审批、引导、压缩、排队、检查点和通知不需要另做。首次 `bot.list` 创建默认 bot「Loom」（引擎为 Loom Agent）。
- **记忆**：工作区里的 `SOUL.md`、`USER.md`、`MEMORY.md` 由用户和 bot 共同维护。`Store.send` 在每轮开始前（`refreshBotContext`）把三者与工作规则合成为 `AGENTS.md` 和 `CLAUDE.md`。Codex 自行读取 `AGENTS.md`，Loom Agent 与 Claude Code 由 Loom 传入（见「项目规则」），因此不同引擎看到同一份身份与记忆。
- **引擎**：同一引擎换模型时更新会话模型并清空原生句柄；换引擎时清空 `bots.conversation`，下次 `bot.open` 新建会话。
- **定时任务**：`bot_tasks` 存标题、提示词、计划（`every Nm|Nh|Nd`，最短 5 分钟；`daily HH:MM`；`weekdays HH:MM`，本地时间）与上次结果。`DaemonHost` 的定时器每 30 秒在一个事务里认领到期任务并推进下次时间，再在命令锁下启动回合（消息以「[定时任务] 标题」开头，`interactive=false`，环境取该会话或最近一次客户端提供的登录 shell 环境）；bot 正在运行时改为入队。`bot.task.run` 与 `run.start` 一样在事务之外执行，避免与回合自己的写入互锁。

## 工具活动与增量订阅

- [ToolEvent.swift](../../src/Core/LoomCore/Timeline/ToolEvent.swift) 统一处理 Codex、Claude、ACP 和 OpenCode run。每轮以未截断的调用 ID 摘要分配本地序号，回放重试时清除映射。没有 ID 的活动分开记录。只允许展示命令行、相对路径、部分构建与测试结果及补丁行数，不存储工具协议包、混合错误流或补丁原文。命令先去掉 `/bin/zsh -lc` 等登录 shell 外壳和项目根路径（含 `/private` 解析形式）；Codex 的 `commandActions` 若全为读取、搜索或列目录，按该类型记录并显示已解析的命令。含敏感词、heredoc、换行、`../` 或超过 2 KiB 的命令只显示可执行文件名加 `…`。目标与输出合计每次调用最多 4 KiB、每轮最多 256 KiB。
- Codex 的 `webSearch` 记录搜索词；打开网页时记为 `fetch`，只保留站点和路径，去掉查询参数，路径像含敏感信息时只留站点。
- 终端输出由 [RunEventLines.swift](../../src/Core/LoomCore/Timeline/RunEventLines.swift) 生成：各 Agent 的工具名统一成一个词，每次调用一行，结果带来新信息时才有第二行；没有详情的旧事件保留短标签。
- [TurnSnapshot.swift](../../src/Core/LoomCore/Timeline/TurnSnapshot.swift) 在同一读事务获取单轮正文、用量、元数据和日志最高序号。以正文 UTF-8 偏移锚定工具、审批、公开计划及重建提示。更新同一调用时保留首次位置，回合结束时仍未完成的调用标记为未返回结果。
- `chatTimeline` 增加 `turn.recent(id,before?,limit?)` 和 `turn.snapshot(id,offset?)`。前者按同会话回合 ID 向前取页，默认 8 轮，最多 32 轮，携带更早部分的用量和最近上下文。按编码大小缩短页长，超大单轮由 [TimelineClient.swift](../../src/Core/LoomCore/Timeline/TimelineClient.swift) 分段读回并校验摘要，内容变化时重新获取。
- `run.subscribe` 指定 `details=1` 时，每页至多 64 条，附工具详情与累计用量，省略时保留原响应。跳过重复序号，缺口重试两次后读快照。结束后只校正最后一轮。完整导出仍使用 `turn.list`。

## Chat 换模型

- `run.start` 通过 `chatModel` 协商换模。省略 `expectedModel` 与 `nextModel` 时沿用当前模型。变更时必须同时发送两项，原模型为空字符串代表未指定，目标为空字符串代表恢复 Agent 设置中的默认模型。换模重试在实际发送和断线重传时同时检查 `chatRetry`。
- 后台获取会话租约后检查会话类型、适配器、预期原模型和模型标识。将生效模型传给 `RuntimeConfiguration` 和适配器。受理事务同时写入回合、`turn_attempts` 和回执，模型变化时还更新会话并清空旧句柄。受理前出错全部回滚。受理后的模型访问失败保留在新回合，允许再次换模。
- 模型改变时不复用旧进程和原生会话，按重试的预算回放成功问答。模型相同时仍按原有配置判断能否续接。回合结束时保存适配器最后报告的有效模型名，不把它写回会话默认值。

## Chat 重试

- 新后台在握手中声明 `chatRetry`。App 通过 `revisionWithCapabilities()` 复用轮询连接的握手结果，发送 Chat 重试时在实际 `run.start` 连接再次检查。Research 重试仍兼容旧后台。
- 用户主动重试会生成新的请求编号，并通过 `retry` 指定原回合 ID。后台持有会话租约、恢复中断后，核对最后一轮 ID、问题原文和状态（`failed`、`timedOut`、`cancelled`、`interrupted`）。相同请求重传先查回执，其他客户端抢先启动后不能再次重试旧回合。
- 原记录与文件保持不变。Chat 重试按本次权限执行，重建上下文只取最近 8 轮成功问答，逐轮限制问题 1500 字符、回答 2500 字符。Research 仍只读。已取消的请求在受理后、启动 Agent 前检查取消状态。

## 下一轮排队

- `chatQueue` 由 `loomd` 按会话维护持久化待发队列（`queued_turns` 表，见 [TurnQueue.swift](../../src/Core/LoomCore/Runtime/TurnQueue.swift)），提供 `queue.list`、`queue.enqueue`、`queue.update`、`queue.cancel`、`queue.resume`。写操作均带 `request` 幂等回执。
- 队列条目保存唯一 ID、顺序、草稿、附件路径、模型变更和权限意图，但**严格不持久化 `full` 权限**（数据库约束限定 `read`/`ask`/`auto`，入队或编辑传入 `full` 时自动降级为 `ask` 并附带提示）。
- 仅在当前回合以 `completed` 正常结束且会话配置（项目目录、Agent 可用性、预期模型、权限）仍有效时按 FIFO 顺序原子认领并启动下一条；条目在与 `turns` 写入同一受理事务中移出队列，避免丢失或重复消费。
- 停止、失败、超时、中断、配置失效或 `loomd` 重启时暂停队列并保留待确认草稿；重启对账先清理已在 `turns` 受理的请求再暂停剩余条目，防止重复执行。

## 回合改动（检查点）

[Checkpoints.swift](../../src/Core/LoomCore/Storage/Checkpoints.swift)：Chat 回合在可写权限（`ask`/`auto`/`full`）且项目是 Git 工作树时，`Store.send` 在启动 Agent 前和回合结束后（无论成败）各做一次快照。

- 每个项目一个私有裸仓库 `runtime-v2/checkpoints/<路径 SHA-256 前 12 字节>.git`，`objects/info/alternates` 指向用户仓库的对象库，并复制用户 `info/exclude`；快照用私有 `GIT_INDEX_FILE` 执行 `add -A` + `write-tree`，引用写到 `refs/loom/<turn>/before|after`。只读用户仓库，不改其索引、引用、钩子或配置。
- 直接运行 git（Homebrew 或 Xcode 命令行工具；仅有 `/usr/bin/git` 存根时跳过），不经 shell，关闭钩子、fsmonitor 与 LFS 过滤，环境只保留 `PATH`、`HOME`、`LANG`。大于 5 MiB 的未跟踪文件不进快照。
- `checkpoints` 表记录前后树与文件数、增删行数；期间同项目还有其他运行中回合时记 `overlap`。快照失败只写一条 `runtime` 事件，不影响回合。
- `turn.changes {id, path?}` 返回 `TurnChanges`：文件列表（状态、增删行，二进制为空）、`overlap`，指定 `path` 时附该文件补丁，超过 512 KiB 置 `tooLarge`。每个文件带 `state`（`applied` 可撤销、`undone` 已撤销、`edited` 回合之后又被改过）。`Turn.changes` 摘要随 `turn.recent`/`turn.list` 返回。
- `turn.revert {id, paths?, redo?}` 撤销或恢复一个回合的改动（[TurnRevert.swift](../../src/Core/LoomCore/Storage/TurnRevert.swift)）。逐个文件比对当前内容与快照：只改仍与回合结束时（恢复时为回合开始时）一致的文件，其余列为 `conflicts` 且不写入。项目里有回合、检查或提交在进行时拒绝。只写工作区文件，不动用户仓库的索引与引用。

## 审阅与检查

代码在 [Projects/](../../src/Core/LoomCore/Projects/)、[DaemonHost+Projects.swift](../../src/Core/LoomCore/Daemon/DaemonHost+Projects.swift)、[DaemonHost+Checks.swift](../../src/Core/LoomCore/Daemon/DaemonHost+Checks.swift)。设计与取舍见 [自我迭代计划](../plans/2026-12-23/09:53-self-development-loop.md)。

- **未提交改动与提交**：`project.changes` 返回分支、当前提交和相对它的文件列表，指定 `path` 时附补丁。`project.commit` 只提交所选文件，其他已暂存的内容保持暂存；使用用户自己的 git 配置和钩子，钩子失败时返回原因。不推送。
- **检查**：每个项目保存一组命令（`project_checks`）。`check.start` 按顺序执行，遇到失败停止，每条最长 30 分钟，输出随运行更新，结果写入 `check_runs`（每个项目最多保留 200 次）。命令以用户权限在项目目录中运行，不经过 Agent 的沙箱，因此只由用户添加，Agent 不能修改。
- **自动检查与修复**：开启后，可写 Chat 回合成功结束、确实改了文件且队列为空时自动检查。失败时把命令与输出末尾作为新一轮发回同一对话，权限沿用原回合（「全部授权」会降为「问我」，与排队消息一致），到设定轮数（最多 10）为止；用户发送新消息会取消正在进行的自动检查。
- `runtime.restartWhenIdle` 把进行中的检查与提交也算作忙碌；`loomd` 重启后，遗留的运行中检查标为中断。

## 项目规则

[ProjectRules.swift](../../src/Core/LoomCore/Agents/ProjectRules.swift) 读取项目根目录的 `AGENTS.md` 或 `CLAUDE.md`（最多 32 000 字节，跳过符号链接）。Loom Agent 优先 `AGENTS.md`。Claude Code 的受限模式不会自己读 `CLAUDE.md`，所以由适配器以 `--append-system-prompt` 传入，优先 `CLAUDE.md`；规则变化时关闭旧进程并清空原生会话。Codex 自行读取 `AGENTS.md`。

## 版本与升级后切换

- 版本只有一处：[LoomVersion.swift](../../src/Core/LoomCore/Release/LoomVersion.swift)（`LoomVersion.current`），App、`loomd`、`loom` 共用。仓库根目录的 `VERSION` 与 `src/macOS/project.yml` 的 `MARKETING_VERSION`、`CURRENT_PROJECT_VERSION` 由 `scripts/set-version.sh` 一并改写，单测核对三者一致。构建号是设定版本时的本地时间，格式 `YYMMDDHHmm`（如 `2612232040`），脚本拒绝不大于当前值的构建号；`0.1.3` 及更早的发布版为 1 到 4。`loom --version`、`loomd --version` 输出同一值，`loom runtime info` 同时显示两端版本。
- App 每次连上新的 `loomd` 实例（`revision` 前 36 位是实例 ID）都读一次 `runtime.info`。若 `loomd` 比 App 旧且支持 `restartWhenIdle`，就调用 `runtime.restartWhenIdle`。
- `loomd` 收到后照常工作，不拒绝任何请求；接受循环约每秒检查一次，没有运行中的回合、检查或提交、排队待发的回合、待答审批，也没有存活终端（或请求带 `terminals=close`）时，标记关闭、停止监听并以 0 退出。标记之后到达的写请求和 `terminal.new` 直接断开连接而不回复，客户端按断线重试（写请求有回执），连上的是 launchd 或客户端重新拉起的包内新版 `loomd`。实现见 [DaemonHost+Restart.swift](../../src/Core/LoomCore/Daemon/DaemonHost+Restart.swift)。
- 不报告版本的旧 `loomd` 无法自行退出：设置页提供「重启后台服务」，仅在没有运行中回合、审批和存活终端时向其发送 SIGTERM。
- 升级时进行中的回合和终端不跨进程保留，那是 [ADE 路线图阶段八](../plans/2026-12-10/08:50-ade-roadmap.md#11-阶段八daemon-升级不中断大最后做)。

## 权限与审批

- [AccessMode.swift](../../src/Core/LoomCore/Models/AccessMode.swift)：`read`（Research、诊断，内部使用）、`ask`、`auto`、`full`。各 Agent 的参数映射见 [2026-12-10 三档权限计划](../plans/2026-12-10/06:56-permission-modes-terminal-polish.md)。
- [Permissions.swift](../../src/Core/LoomCore/Runtime/Permissions.swift)：`PermissionBroker` 只存在于持有回合的 `loomd`。Agent 发来的审批请求成为不可变的 `PermissionRequest`，客户端用 `permit.list` 读取、`permit.answer` 作答，首个有效答复生效。没有审批客户端在线且未要求等待时直接拒绝。
- 会话级允许：请求带可选 `sessionScope`，编辑类工具（Claude `Edit`/`Write`/`MultiEdit`/`NotebookEdit`、Codex `file change`）为 `edits`，命令（Claude `Bash`、Codex `command`）为完整命令原文的 `command`，其他请求不可按会话允许。`permit.answer` 带 `remember=1` 且为允许时，broker 在内存中为该会话记下范围（每会话最多 64 条，`loomd` 退出即失效，不落盘）。之后同范围请求仍记 `requested` 再立即记 `decided · allow` 并投递，不再弹出审批。拒绝从不产生规则。CLI 对应 `loom permit allow ID --for-chat`。
- Research 一律只读；引用由 [Research.swift](../../src/Core/LoomCore/Research/Research.swift) 在打开时按目录句柄逐级解析，并校验行范围与内容指纹，防止符号链接逃逸出项目。

## 原生终端

[NativeTerminals.swift](../../src/Core/LoomCore/Terminals/NativeTerminals.swift) 与 [TerminalSession.swift](../../src/Core/LoomCore/Terminals/TerminalSession.swift)：`loomd` 持有 PTY 并在服务端运行 SwiftTerm，保证窗口断开时 TUI 仍能收到终端设备应答。同一时刻只有一个窗口持有输入。输入与滚屏只存在于内存；受理回执写入数据库，避免重连时启动第二个 TUI。支持 OSC 7501 的程序可报告工作、空闲或等待状态；Claude Code 的状态钩子通过启动参数注入，不修改用户设置文件。
