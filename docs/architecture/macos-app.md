# macOS 客户端

源码在 [src/macOS/App/](../../src/macOS/App/)，工程由 [project.yml](../../src/macOS/project.yml) 经 XcodeGen 生成。Loom scheme 构建 App（内嵌 `loomd` 与 LaunchAgent plist）和命令行 `loom`，测试目标为 [UITests](../../src/macOS/UITests/)。

## 状态与数据流

- [Workspace.swift](../../src/macOS/App/State/Workspace.swift) 是窗口唯一的模型：持有 `DaemonClient`、当前页面（`Page`：会话、计划、资料库、终端、设置）、所选项目、Agent、模型与权限档位。
- 每 0.5 秒查询 `revision` 和 `permit.list`，后者同时登记交互客户端。普通流式更新只检查状态和审批变化。支持 `chatTimeline` 的后台通过 `turn.recent` 异步加载最近一页 Chat 和未加载部分的用量。Research 为保留引用编号继续读完所有报告页。
- [Workspace.swift](../../src/macOS/App/State/Workspace.swift) 以选择代次和运行 ID 隔离异步结果。后台按 `highSeq` 串行合并事件，每批只替换当前尾轮，结束时取一次单轮快照。切换时取消跟随，断线后延迟重取。旧后台仍通过 `turn.list` 重读历史。
- [TranscriptScroll.swift](../../src/macOS/App/Features/Conversations/Shared/TranscriptScroll.swift) 在加载旧页时将视图定位到此前第一轮，保留上翻暂停和主动发送跟随。窗口打开期间按会话记住阅读位置（[TranscriptAnchor.swift](../../src/Core/LoomCore/Conversations/TranscriptAnchor.swift)）；第一次打开已完成的研究报告时从最后一份报告的开头显示，Chat 从末尾显示。
- 从 `revision` 同一次握手读取 `chatRetry`、`chatModel`、`chatTimeline` 和 `attention`。临时状态读取失败保留旧状态并重试。旧后台缺少 `chatRetry` 时可取回原文编辑，隐藏 Chat 重试按钮。
- 现有 Chat 的待选模型按会话 ID 暂存，可撤销。受理成功后只清除原会话的选择。输入框和模型错误卡片共用模型面板，运行中禁用。旧后台不显示入口，自定义 ACP 暂不提供会话换模。历史回合读取各自的 `TurnAttempt`，展示请求模型、不同的上报模型和换模后的上下文重建提示。
- 输入框以会话 ID 区分草稿，新建页以会话类型和项目区分。草稿只保留在内存。默认回车发送、⇧↩ 换行，可在设置「通用」改为 ⌘↩ 发送。发送失败且已有新输入时可手动取回原文。⌘N 和侧栏共用 `newConversation()`，继承当前项目。
- Chat 的 Ask、Auto 按资料目录与会话分别记忆。Full 仅保存在内存，同时把该会话的恢复值写成 Ask。切换新建页的项目或 Agent 时重置为 Ask。旧全局权限偏好不再读取。
- 待审批列表按会话和运行 ID 过滤，当前对话只显示第一项可操作请求。其他会话和终端页提供跳转，菜单栏与通知按请求 ID 作答。
- 审批卡（`Shared/ApprovalCard.swift`）按请求内容排版：命令完整换行显示并附原因、工作目录和联网提示；Claude `Edit`/`MultiEdit`/`Write`、Codex 文件改动与 ACP diff 以 `DiffView` 显示将写入的差异；无法识别的请求回退为格式化 JSON。按钮：拒绝 ⌘D、允许 ⌘Y；后台支持 `approveSession` 且请求带 `sessionScope` 时另有「本会话允许所有编辑 / 本会话始终允许此命令」⇧⌘Y。
- 回合正文中连续的工具合并为一组（`ToolGroup`），标题按类型汇总（读取 N 个文件 · 运行 N 条命令 · 编辑 N 个文件），组内每行显示动词与真实命令或路径，有运行中的工具时自动展开。审批提示并入它所答复的工具行；被拒绝的工具显示「已拒绝」而非失败。旧回合仍用工具次数开关。
- 有检查点的 Chat 回合在正文后显示「改动 N 个文件 +x −y」，点开改动面板（`Review/ChangesPanel.swift`）。「本回合」可按文件或整体撤销与恢复；「未提交」列出项目相对上次提交的全部改动，可勾选文件填写说明后提交。点行号写评论，所有评论汇成一条消息放进输入框，由用户检查后发送。页头的「未提交的改动」可随时打开同一面板。
- 回合下方显示项目检查的状态：运行检查、查看输出、把失败交给 Agent。检查命令、自动运行与修复轮数在 `CheckSettingsSheet` 设置。Loom 自动发出的修复消息标为「Loom 自动发送 · 第 N 次修复」，默认折叠。以上入口按后台能力 `revert`、`projectChanges`、`projectChecks` 显示。
- 所在目录与分支的标记（`Worktrees/CheckoutChip.swift`）：会话页头显示「⑂ 名称 │ 分支」，在项目目录时只显示分支，点开可看改动、领先与落后的提交、目录。侧栏把 Worktree 列在来源项目下面，名称和分支各占一行。输入框的目录选择（`Pickers/CheckoutChoice.swift`）在新对话前切换或新建 Worktree，已输入的草稿保留。管理窗口负责合并、移除、恢复和打开外部 Worktree；合并冲突可交给 Agent，提示会填入该 Worktree 的新对话，由用户发送。
- 新研究从三种开始方式进入：读懂项目、查一个主题、对比产品（`Research/ResearchStart.swift`），各自填好问题和研究方式。输入框的「研究方式」（`Pickers/BriefChoice.swift`）随时可改；同一研究的后续提问沿用上次的来源，计划和对比只用一次。
- 报告（`Research/Components/`）：窗口够宽时右侧显示目录，点击跳到章节；正文下方列出引用的文件和网页；带资料库的报告显示「打开」卡片；页脚可存为 Markdown。
- 资料库页（`Features/Library/`，状态在 `State/LibraryModel.swift`）：先列出所有主题，进入后按产品、功能或对照表浏览。点功能可看哪些产品具备、各自怎样实现；点产品可看它的全部功能。可按标签和文字筛选，也可只看自己的产品没做全的功能。「深入研究」「更新资料库」会新建研究并填好问题，由用户发送。
- 计划页（`Features/Plan/`，状态在 `State/PlanModel.swift`，操作在 `State/Workspace+Plan.swift`）：「任务」按待检查、进行中、待办、完成分组，点开后就地编辑标题和说明；「计划文档」左侧列表、右侧正文。「开始」和「交给 Agent」只新建对话并填好草稿，`taskDrafts` 记住草稿对应的任务，发送成功后才关联。会话页头的任务标记可标为完成或移出任务。
- 输入框的选项放不下时换到第二行，窗口最小 900×556。
- 默认窗口按黄金比例取屏幕大小，侧栏可拖动调整宽度，双击复位，「窗口」菜单可恢复默认大小（[WindowLayout.swift](../../src/macOS/App/Window/WindowLayout.swift)）。
- 发送后到历史加载前，页面显示刚发送的问题和思考中，不回到空白页。切换 Chat / Research 或从终端、设置返回时恢复该标签上次打开的会话；在当前标签上再点一次才新建对话。
- 主按钮、运行中的点和状态标签统一用 Loom 的强调色。loomd 记录的英文结束说明在页脚显示为中文。
- 版本号变化或审批列表变化时读取 `conversation.status`，结果存在 `statuses`。侧栏按关注状态排序并显示状态点；窗口在前台时，正在看的会话的已结束回合自动记为已读。旧版 `loomd` 没有 `attention` 能力时，App 不显示状态，其余功能照旧。
- 侧栏是一个导航列表：Chat、Research、计划、资料库、Bot、终端（同一时刻只高亮一项），下面是「最近」的搜索与历史，底部是「设置」。打开设置时侧栏换成设置导航（返回、Agent、模型服务商、Bot、外观、通知、通用），页面只显示所选标签，不再出现第三栏。`Workspace.settingsTab` 记录当前标签，`openSettings(_:)` 供「添加服务商」等入口直达。
- 全局一套主题：`Agent.skin`、`Agent.tint` 都是 Loom 的强调色（按钮、气泡、开关、运行动画、终端光标），Agent 只在图标（`iconSkin`）上保留各自配色。切换会话不再做换色动画。
- bot 入口打开 bot 会话；bot 工作区里的会话不进普通对话列表和项目选择。bot 会话的页头有「记忆」（编辑 SOUL / USER / MEMORY）、「定时任务」（增删、启停、立即运行）与设置（名称、引擎、权限）。菜单栏面板有「问 Bot」输入框。实现在 `Workspace+Bot.swift` 与 `Features/Bot/BotPanels.swift`。
- Agent 选择器分「本机 Agent」与「Loom Agent · 服务商」两组，选服务商即选定它的模型；Loom Agent 会话的模型显示为「服务商 · 模型」。
- Debug 构建是「Loom Dev」（`com.naijoug.loom.native.debug`），与安装版互不干扰。
- 运行中的 Loom Agent 对话在输入框多一个「引导」（⇧⌘↩），消息并入当前回合；回合已结束时改为排队。
- 新建页默认选 Loom Agent。没有服务商时它仍出现在 Agent 列表里，空白页提示添加服务商并跳到设置。
- 启动后后台读取登录 shell 环境（`hydrateEnvironment`），完成前先显示已找到的 Agent。
- 所有写操作都走 `DaemonClient`，App 本身不打开数据库。

## 目录与文件

App 按「入口 → 状态 → 窗口外壳 → 功能页 → 公共组件」组织。每个文件开头有一段说明它负责什么；单个文件不超过约 470 行。

```
src/macOS/App/
├── main.swift               入口：LoomApp、单窗口、菜单命令、菜单栏
├── AppDelegate.swift        通知代理与启动配置
├── State/                   窗口唯一的模型 Workspace，按职责拆成扩展
├── Window/                  窗口外壳：WorkspaceView、侧栏、通用页头
├── Features/                功能页，每个功能一个目录，私有组件放其 Components/
│   ├── Conversations/       会话（Chat 与 Research 两个 tab）
│   │   ├── Chat/            Chat 页与单轮 ChatTurn
│   │   ├── Research/        Research 页与开始方式；Components/ 为报告、目录、来源、源码面板
│   │   ├── Review/          改动面板、diff 行评论、提交、项目检查
│   │   ├── Composer/        输入框、下一轮队列、@ 文件引用；Pickers/ 为项目/Agent/模型/权限/研究方式
│   │   └── Shared/          Chat 与 Research 共用：会话头、空白页、思考中、工具分组、diff 视图、回合页脚、审批卡、滚动跟随、用量
│   ├── Plan/                计划：任务列表、计划文档、任务标记
│   ├── Library/             资料库：主题、产品、功能、对照表、笔记
│   ├── Worktrees/           分支标记、新建与管理 Worktree
│   ├── Terminals/           终端页；Components/ 为标签、启动器、SwiftTerm 视图与配色
│   ├── Settings/            Agent 设置页；Components/ 为 Agent 行、模型编辑、ACP 登记、模型服务商、外观（字体）、通知分区、版本与命令行
│   ├── Bot/                 Loom Bot 的记忆、定时任务与设置面板
│   └── Attention/           通知中心、Dock 角标、菜单栏面板（含「问 Bot」）、状态点
├── Resources/AppIcon.icon   应用图标（Icon Composer 文档）
└── Components/              多个功能共用的视图
    ├── Theme/               Palette/Typo、字体（Fonts.swift）、按钮样式、通用控件（芯片、横幅、搜索框、卡片、状态胶囊）、FlowLayout
    ├── Markdown/            回答排版：分块、代码块、语法高亮
    ├── AgentSkin/           各 Agent 的图标、头像、配色
    ├── Motion.swift         运行动画
    ├── ApprovalLink.swift   跳到待审批项（Chat 与终端页共用）
    └── Utilities.swift      小工具函数
```

| 位置 | 内容 |
| --- | --- |
| [main.swift](../../src/macOS/App/main.swift) | `LoomApp` 入口、单窗口与菜单命令 |
| [State/Workspace.swift](../../src/macOS/App/State/Workspace.swift) | 存储状态、轮询 `loomd`、页面与会话选择；行为分在 `Workspace+Timeline`（消息流加载与跟随）、`+Sending`（发送、重试、停止、下一轮队列）、`+Attention`（审批与关注状态）、`+Agents`（Agent、环境、模型）、`+Projects`（项目、引用源码、文件索引）、`+Conversations`（改名、置顶、归档、删除、搜索）、`+Review`（撤销、检查、评论）、`+Runtime`（`loomd` 版本、升级后切换到包内 `loomd`）。[State/Updater.swift](../../src/macOS/App/State/Updater.swift) 持有唯一的 Sparkle 更新器：Release 构建每天检查一次，菜单「Loom → 检查更新…」可手动检查，安装前询问；Debug 构建的 `SUFeedURL` 为空，不启动更新器 |
| [Window/](../../src/macOS/App/Window/) | `WorkspaceView` 页面切换与错误提示、`SidebarView`、`PageHeader` |
| [Features/Conversations/Chat/](../../src/macOS/App/Features/Conversations/Chat/) | Chat 页：消息流、输入框停靠区、空白页 |
| [Features/Conversations/Shared/TranscriptScroll.swift](../../src/macOS/App/Features/Conversations/Shared/TranscriptScroll.swift) | Chat 和 Research 共享滚动跟随。上翻离开底部暂停，回到 48 pt 范围内、主动发送或点「回到最新」恢复 |
| [ToolActivitySummary.swift](../../src/Core/LoomCore/Timeline/ToolActivitySummary.swift) | 新回合按结构化调用计数，旧回合按可辨认的短标签合并。缺少可靠 ID 时隐藏计数。Chat 在正文之间按连续段落展示工具分组，Research 在活动区集中为一组 |
| [Features/Conversations/Research/](../../src/macOS/App/Features/Conversations/Research/) | Research 页：左侧报告，右侧校验后的源码面板 |
| [Features/Conversations/Composer/](../../src/macOS/App/Features/Conversations/Composer/) | 输入框、排队条、@ 文件弹窗，`Pickers/` 为项目、Agent、模型、权限弹出面板 |
| [Components/Markdown/](../../src/macOS/App/Components/Markdown/) | 回答的 Markdown 分块排版：列表、表格、提示块、代码高亮、diff |
| [Features/Terminals/](../../src/macOS/App/Features/Terminals/) | 终端启动页、会话标签、SwiftTerm 视图（`NativeTerminalView` 同时编入 UITests） |
| [Features/Settings/](../../src/macOS/App/Features/Settings/) | Agent 设置、测试连接、添加 ACP Agent、模型服务商（`ProviderSettings`：预设、编辑、测试、删除，Key 只写不读）、通知分区；「版本与命令行」分区显示 App 与 `loomd` 版本、更新（自动检查开关、立即检查、上次检查时间）、等待切换的原因（关闭终端可立即切换），并把包内 `Contents/Helpers/loom` 链接到 `~/.local/bin/loom`（只替换符号链接，不覆盖普通文件；PATH 里没有该目录时给出提示） |
| [Features/Attention/](../../src/macOS/App/Features/Attention/) | `AttentionCenter`：比较两次状态，发系统通知（审批带允许和拒绝按钮）、更新 Dock 角标、处理通知点击；状态点 `AttentionIndicator`；菜单栏面板 |
| [Components/](../../src/macOS/App/Components/) | 设计系统、各 Agent 的图标与配色、运行动画、共用小控件 |
| [Resources/AppIcon.icon](../../src/macOS/App/Resources/AppIcon.icon) | 应用图标：深色底（`#1C1D2A`）上斜向编织的 3×3 平纹，经线 `#7B7BFF`、纬线 `#5A5AE0` 上下交错，寓意 Loom（织布机）把多个 Agent 织到一起。图层是 SVG，Xcode 编译为 `Assets.car`，并为 macOS 26 之前的系统生成 `AppIcon.icns`。`project.yml` 用 `fileTypes.icon` 把 `.icon` 当作单个资源，`ASSETCATALOG_COMPILER_APPICON_NAME` 设为 `AppIcon`。生成脚本与预览在 `.designs/app-icon-2026-12-14/` |

放置规则：只被一个功能用的视图放在该功能目录（或其 `Components/`）；被两个以上功能用的放到 `App/Components/`；Chat 与 Research 共用的会话视图放在 `Conversations/Shared/`。

## 通知、角标与菜单栏

- 通知由 App 发出：`AttentionCenter` 比较前后两次 `statuses`，第一次只记基线。新审批、`running` 变为 `unread`（完成）或 `failed` 时提醒；窗口在前台时正在看的会话不提醒。通知只携带会话和审批 ID，问题与命令不进通知中心。
- 设置页「外观」分区：显示模式（跟随系统 / 浅色 / 深色）、界面字体（Fira Code / 系统字体）、代码字体（Fira Code / SF Mono / Menlo）与字号（小 / 标准 / 大），默认都是 Fira Code。Fira Code 的五个字重放在 `Resources/Fonts/`（附 SIL OFL 1.1 许可 `OFL.txt`），启动时按进程注册。`Typo` 每次读取这些偏好；偏好变化时 `LoomApp` 给窗口根视图换 `id` 整体重建，终端新建时用代码字体。偏好键不能带点号：`@AppStorage` 以键值观察监听 UserDefaults，点号会被当成键路径，导致 App 主体不停重算。中文字形由系统回退到苹方。
- 主题色是一种偏灰的长春花蓝（`Palette.accent` 浅色 `#5A5FA6`、深色 `#9DA1D6`），Loom 图标渐变与终端光标、选区同色系。
- 设置页「通知」分区：审批和失败默认开，完成默认关。第一次打开开关时向系统申请权限。退出 Loom 后不再提醒，后台任务照常运行。
- Dock 角标是待答审批数。菜单栏图标默认在有待处理会话（含运行中）时出现，也可设为始终显示或不显示。

## 后台服务的启动

`DaemonClient` 首次连接失败时：

1. 安装在 Applications 且签名有效的 App：通过 `SMAppService.agent` 注册 [com.naijoug.loom.loomd.plist](../../src/macOS/Packaging/com.naijoug.loom.loomd.plist)。状态为已启用时由 launchd 启动 `loomd`。
2. 未在「登录项与扩展」获得允许、注册失败（例如临时签名）、开发构建或独立 CLI：直接启动 `Contents/Library/LaunchServices/loomd` 或同目录的 `loomd`。这种方式下重启电脑后需打开 Loom 才会恢复后台服务；未获允许时，设置页「版本与命令行」显示「开机后自动运行」一行，可打开系统的登录项设置。
3. 之后获得允许时，launchd 启动的 `loomd`（以 `XPC_SERVICE_NAME` 识别）会等待直接启动的那个退出，再接管资料目录，不会反复退出重启。手动启动的第二个 `loomd` 仍立即报错退出。
