# 数据与存储

## 资料目录

用户资料与仓库分开存放，项目目录只作为 Agent 的工作目录。

```
~/Library/Application Support/Loom Native/     （LOOM_DATA_DIR 可覆盖）
├── loom.sqlite                 P2 之前的旧库，只读保留
└── runtime-v2/
    ├── runtime.sqlite          当前库，loomd 独占写入
    ├── locks/<conversation>    回合租约（OS 文件锁，跨宿主互斥）
    ├── checkpoints/<hash>.git  每个 Git 项目一个私有裸仓库，存回合前后快照
    ├── provider-keys.json      模型服务商的 API Key（0600，只由 loomd 读写）
    ├── loom-agent/<id>.json    Loom Agent 的原生会话：压缩摘要、文件清单与切点之后的消息（0600）
    ├── skills/<name>/SKILL.md  Loom 管理的 skill（`loom skill new|add`）
    ├── prompts/<name>.md       Loom 管理的提示模板（`loom prompt new|add`）
    ├── bots/<id>/              Loom Bot 工作区：SOUL.md、USER.md、MEMORY.md，及每轮生成的 AGENTS.md、CLAUDE.md
    └── workspaces/<conversation>  无项目 Research 的独立工作目录
```

- 路径由 [DaemonProfile.swift](../../src/Core/LoomCore/Daemon/DaemonProfile.swift) 解析。它先解析已存在的父级符号链接，保证所有客户端算出同一个 socket 名。
- 首次启动新版 `loomd` 时，用 SQLite 在线备份复制旧 `loom.sqlite`，核对完整性和记录数后才启用 `runtime.sqlite`；旧库保持原样，旧版仍可打开。
- `scripts/debug.sh` 预览默认使用 `.build/desktop/preview-data/`，测试一律用临时 `LOOM_DATA_DIR`。

## SQLite 表

定义在 [Store.swift](../../src/Core/LoomCore/Storage/Store.swift)、[Metrics.swift](../../src/Core/LoomCore/Runtime/Metrics.swift)、[RunJournal.swift](../../src/Core/LoomCore/Storage/RunJournal.swift)、[TurnQueue.swift](../../src/Core/LoomCore/Runtime/TurnQueue.swift)、[ConversationManagement.swift](../../src/Core/LoomCore/Conversations/ConversationManagement.swift)、[ProjectChecks.swift](../../src/Core/LoomCore/Projects/ProjectChecks.swift)、[Worktrees.swift](../../src/Core/LoomCore/Projects/Worktrees.swift)、[PlanTask.swift](../../src/Core/LoomCore/Planning/PlanTask.swift) 和 [NativeTerminals.swift](../../src/Core/LoomCore/Terminals/NativeTerminals.swift)。

| 表 | 内容 |
| --- | --- |
| `projects` | 已登记的项目路径 |
| `conversations` | Chat / Research 会话：所属项目、Agent、模型、Agent 原生会话 ID（`native`） |
| `conversation_meta` | 会话的置顶与归档标记；没有这一行表示都未设置 |
| `turns` | 每回合的问题、回答、状态与说明；`(conversation, request)` 唯一，保证重试幂等 |
| `turn_attempts` | 以回合 ID 为主键，记录重试来源、请求模型、可选的 Agent 上报模型和是否换模。旧回合无记录时不推断模型。新回合请求模型为空表示由 Agent 决定 |
| `events` | 开始、工具、运行时、审批、上下文重建与结束等事件。模型信息单独存入 `turn_attempts` |
| `turn_event_details` | 仅运行库。以 `(run,seq)` 关联日志，保存版本和工具展示字段。工具事件触发日志的同一事务写入，旧数据不回填。未知版本、仅有迁移快照或正文不匹配时使用原正文与短标签 |
| `journal` | 供 `run.subscribe` 按游标读取的带序号日志。触发器写入一般事件和异常中断，`Service.flush` 在追加 `turns.answer` 的同一事务直接写入 `textDelta` |
| `receipts` | 写请求的幂等回执（方法、请求编号、参数签名、结果） |
| `approvals` | 审批请求、投递阶段与决定 |
| `research_requests` | Research 创建请求与会话的对应关系 |
| `reads` | 每个会话已读到的回合；升级时把已有的已结束回合记为已读 |
| `turn_metrics` | 每回合的开始/结束时间（Unix 秒）、输入/缓存读/缓存写/输出/推理 token、上下文占用与窗口、费用（百万分之一美元）、失败类别 `errorKind`；旧回合没有这一行（[Metrics.swift](../../src/Core/LoomCore/Runtime/Metrics.swift)） |
| `queued_turns` | 按会话维护的下一轮待发队列（顺序、草稿、附件路径、模型变更、权限意图、请求编号、状态与说明）；权限列约束为 `read`/`ask`/`auto`，不持久化 `full`（[TurnQueue.swift](../../src/Core/LoomCore/Runtime/TurnQueue.swift)） |
| `bots` | Loom Bot：名称、引擎、模型、权限档、当前会话（[Bot.swift](../../src/Core/LoomCore/Bot/Bot.swift)） |
| `bot_tasks` | Bot 定时任务：标题、提示词、计划、启用、下次时间、上次运行与结果（[BotTasks.swift](../../src/Core/LoomCore/Bot/BotTasks.swift)） |
| `model_providers` | Loom Agent 的模型服务商设置（JSON 正文与排序），不含 Key（[ModelProvider.swift](../../src/Core/LoomCore/Providers/ModelProvider.swift)） |
| `checkpoints` | 可写 Chat 回合的快照：私有仓库路径、前后树 ID、文件数、增删行数、`overlap`、已撤销的文件数 `undone`（[Checkpoints.swift](../../src/Core/LoomCore/Storage/Checkpoints.swift)） |
| `project_checks` | 每个项目的检查命令、是否自动运行、最多修复轮数 |
| `worktrees` | Worktree 与来源项目的对应：目录、名称、分支、起点分支、是否由 Loom 新建、是否已移除；移除且分支为空表示分支也已删除 |
| `tasks` | 任务：标题、说明、所属项目、阶段（`todo`、`doing`、`done`）、顺序、来源（计划文档或资料库功能）。「待检查」不落库，由关联对话的状态推出 |
| `task_conversations` | 对话属于哪个任务；一个对话最多属于一个任务，删除对话时一并删除 |
| `check_runs` | 检查结果：所属项目、会话与回合、状态、开始时间、各步骤的退出码与输出末尾；每个项目最多 200 条，随会话删除 |
| `citations` | Research 引用的文件、行范围与内容指纹 |
| `local_agents` `acp_agents` `agent_backends` | Agent 启用状态、路径、模型、ACP 启动器、OpenCode 后端选择 |
| `terminal_launches` `terminal_hooks` | 终端受理回执与 Claude 状态钩子开关 |

## 不落盘的内容

- 登录 shell 环境快照（`LaunchEnvironment`）只在内存中，随请求传给本次子进程。
- 终端输入和滚屏只保存在 `loomd` 内存；重启后台服务会结束原终端。
- Agent 的原始 stderr 不保存，只记录分类；诊断事件省略凭据。
- `full`（全部授权）权限模式不落盘到 `queued_turns`；入队或编辑时降级为 `ask`。
- 「本会话始终允许」规则只在 `loomd` 内存中。
- 快照内容存在私有检查点仓库（与用户仓库共享对象），数据库只存树 ID 与统计；补丁按需由 git 生成，不写入数据库。

## Socket

`/tmp/loom-<uid>/`（0700）下以资料目录路径的 SHA-256 前 16 字节命名的 `.sock`。启动时若已有监听者则拒绝第二个 `loomd`；陈旧 socket 先确认无人监听再删除。
