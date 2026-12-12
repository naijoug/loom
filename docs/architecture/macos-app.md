# macOS 客户端

源码在 [src/macOS/App/](../../src/macOS/App/)，工程由 [project.yml](../../src/macOS/project.yml) 经 XcodeGen 生成。Loom scheme 构建 App（内嵌 `loomd` 与 LaunchAgent plist）和命令行 `loom`，测试目标为 [UITests](../../src/macOS/UITests/)。

## 状态与数据流

- [Workspace.swift](../../src/macOS/App/Workspace.swift) 是窗口唯一的模型：持有 `DaemonClient`、当前页面（`Page`：会话、终端、设置）、所选项目、Agent、模型与权限档位。
- 每 0.5 秒查询 `revision` 和 `permit.list`，后者同时登记交互客户端。普通流式更新只检查状态和审批变化。支持 `chatTimeline` 的后台通过 `turn.recent` 异步加载最近一页 Chat 和未加载部分的用量。Research 为保留引用编号继续读完所有报告页。
- [Workspace.swift](../../src/macOS/App/Workspace.swift) 以选择代次和运行 ID 隔离异步结果。后台按 `highSeq` 串行合并事件，每批只替换当前尾轮，结束时取一次单轮快照。切换时取消跟随，断线后延迟重取。旧后台仍通过 `turn.list` 重读历史。
- [TranscriptScroll.swift](../../src/macOS/App/TranscriptScroll.swift) 在加载旧页时将视图定位到此前第一轮，保留上翻暂停和主动发送跟随。尚未记录跨会话滚动偏移。
- 从 `revision` 同一次握手读取 `chatRetry`、`chatModel`、`chatTimeline` 和 `attention`。临时状态读取失败保留旧状态并重试。旧后台缺少 `chatRetry` 时可取回原文编辑，隐藏 Chat 重试按钮。
- 现有 Chat 的待选模型按会话 ID 暂存，可撤销。受理成功后只清除原会话的选择。输入框和模型错误卡片共用模型面板，运行中禁用。旧后台不显示入口，自定义 ACP 暂不提供会话换模。历史回合读取各自的 `TurnAttempt`，展示请求模型、不同的上报模型和换模后的上下文重建提示。
- 输入框以会话 ID 区分草稿，新建页以会话类型和项目区分。草稿只保留在内存。发送失败且已有新输入时可手动取回原文。⌘N 和侧栏共用 `newConversation()`，继承当前项目。
- Chat 的 Ask、Auto 按资料目录与会话分别记忆。Full 仅保存在内存，同时把该会话的恢复值写成 Ask。切换新建页的项目或 Agent 时重置为 Ask。旧全局权限偏好不再读取。
- 待审批列表按会话和运行 ID 过滤，当前对话只显示第一项可操作请求。其他会话和终端页提供跳转，菜单栏与通知按请求 ID 作答。
- 版本号变化或审批列表变化时读取 `conversation.status`，结果存在 `statuses`。侧栏按关注状态排序并显示状态点；窗口在前台时，正在看的会话的已结束回合自动记为已读。旧版 `loomd` 没有 `attention` 能力时，App 不显示状态，其余功能照旧。
- 启动后后台读取登录 shell 环境（`hydrateEnvironment`），完成前先显示已找到的 Agent。
- 所有写操作都走 `DaemonClient`，App 本身不打开数据库。

## 页面与文件

| 文件 | 内容 |
| --- | --- |
| [main.swift](../../src/macOS/App/main.swift) | `LoomApp` 入口、单窗口与菜单命令 |
| [WorkspaceView.swift](../../src/macOS/App/WorkspaceView.swift) | 侧栏 `SidebarView`、页面切换、通用页头 |
| [ConversationView.swift](../../src/macOS/App/ConversationView.swift) | Chat 页：会话头、消息流、输入框停靠区、空白页 |
| [TranscriptScroll.swift](../../src/macOS/App/TranscriptScroll.swift) | Chat 和 Research 共享滚动跟随。上翻离开底部暂停，回到 48 pt 范围内、主动发送或点「回到最新」恢复 |
| [ToolActivitySummary.swift](../../src/Core/LoomCore/ToolActivitySummary.swift) | 新回合按结构化调用计数，旧回合按可辨认的短标签合并。缺少可靠 ID 时隐藏计数。Chat 在正文之间展示工具卡片，Research 在活动区集中展示 |
| [ResearchView.swift](../../src/macOS/App/ResearchView.swift) | Research 页：左侧报告，右侧校验后的源码面板 |
| [Composer.swift](../../src/macOS/App/Composer.swift)、[ComposerPickers.swift](../../src/macOS/App/ComposerPickers.swift) | 输入框与项目、Agent、模型、权限弹出面板 |
| [AnswerText.swift](../../src/macOS/App/AnswerText.swift) | 回答的 Markdown 分块排版：列表、表格、提示块、代码高亮、diff |
| [TerminalPage.swift](../../src/macOS/App/TerminalPage.swift)、[NativeTerminalView.swift](../../src/macOS/App/NativeTerminalView.swift) | 终端启动页、会话标签、SwiftTerm 视图 |
| [SettingsPage.swift](../../src/macOS/App/SettingsPage.swift) | Agent 设置、测试连接、添加 ACP Agent |
| [Attention.swift](../../src/macOS/App/Attention.swift) | `AttentionCenter`：比较两次状态，发系统通知（审批带允许和拒绝按钮）、更新 Dock 角标、处理通知点击；`AppDelegate` |
| [MenuBar.swift](../../src/macOS/App/MenuBar.swift) | 状态点 `AttentionIndicator`、菜单栏面板、设置页的通知分区 |
| [Theme.swift](../../src/macOS/App/Theme.swift)、[AgentSkin.swift](../../src/macOS/App/AgentSkin.swift)、[Motion.swift](../../src/macOS/App/Motion.swift) | 设计系统、各 Agent 的图标与配色、运行动画 |

## 通知、角标与菜单栏

- 通知由 App 发出：`AttentionCenter` 比较前后两次 `statuses`，第一次只记基线。新审批、`running` 变为 `unread`（完成）或 `failed` 时提醒；窗口在前台时正在看的会话不提醒。通知只携带会话和审批 ID，问题与命令不进通知中心。
- 设置页「通知」分区：审批和失败默认开，完成默认关。第一次打开开关时向系统申请权限。退出 Loom 后不再提醒，后台任务照常运行。
- Dock 角标是待答审批数。菜单栏图标默认在有待处理会话（含运行中）时出现，也可设为始终显示或不显示。

## 后台服务的启动

`DaemonClient` 首次连接失败时：

1. 安装在 Applications 且签名有效的 App：通过 `SMAppService.agent` 注册 [com.naijoug.loom.loomd.plist](../../src/macOS/Packaging/com.naijoug.loom.loomd.plist)，需要用户在「登录项与扩展」批准。
2. 注册失败（例如临时签名）、开发构建或独立 CLI：直接启动 `Contents/Library/LaunchServices/loomd` 或同目录的 `loomd`。这种方式下重启电脑后需打开 Loom 才会恢复后台服务。
