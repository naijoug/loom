# macOS 客户端

源码在 [src/macOS/App/](../../src/macOS/App/)，工程由 [project.yml](../../src/macOS/project.yml) 经 XcodeGen 生成。Loom scheme 构建 App（内嵌 `loomd` 与 LaunchAgent plist）和命令行 `loom`，测试目标为 [UITests](../../src/macOS/UITests/)。

## 状态与数据流

- [Workspace.swift](../../src/macOS/App/Workspace.swift) 是窗口唯一的模型：持有 `DaemonClient`、当前页面（`Page`：会话、终端、设置）、所选项目、Agent、模型与权限档位。
- 每 0.5 秒调用 `revision`，只有版本号变化时才重新读取会话、回合与审批，空闲时请求很轻。
- 启动后后台读取登录 shell 环境（`hydrateEnvironment`），完成前先显示已找到的 Agent。
- 所有写操作都走 `DaemonClient`，App 本身不打开数据库。

## 页面与文件

| 文件 | 内容 |
| --- | --- |
| [main.swift](../../src/macOS/App/main.swift) | `LoomApp` 入口、单窗口与菜单命令 |
| [WorkspaceView.swift](../../src/macOS/App/WorkspaceView.swift) | 侧栏 `SidebarView`、页面切换、通用页头 |
| [ConversationView.swift](../../src/macOS/App/ConversationView.swift) | Chat 页：会话头、消息流、输入框停靠区、空白页 |
| [ResearchView.swift](../../src/macOS/App/ResearchView.swift) | Research 页：左侧报告，右侧校验后的源码面板 |
| [Composer.swift](../../src/macOS/App/Composer.swift)、[ComposerPickers.swift](../../src/macOS/App/ComposerPickers.swift) | 输入框与项目、Agent、模型、权限弹出面板 |
| [AnswerText.swift](../../src/macOS/App/AnswerText.swift) | 回答的 Markdown 分块排版：列表、表格、提示块、代码高亮、diff |
| [TerminalPage.swift](../../src/macOS/App/TerminalPage.swift)、[NativeTerminalView.swift](../../src/macOS/App/NativeTerminalView.swift) | 终端启动页、会话标签、SwiftTerm 视图 |
| [SettingsPage.swift](../../src/macOS/App/SettingsPage.swift) | Agent 设置、测试连接、添加 ACP Agent |
| [Theme.swift](../../src/macOS/App/Theme.swift)、[AgentSkin.swift](../../src/macOS/App/AgentSkin.swift)、[Motion.swift](../../src/macOS/App/Motion.swift) | 设计系统、各 Agent 的图标与配色、运行动画 |

## 后台服务的启动

`DaemonClient` 首次连接失败时：

1. 安装在 Applications 且签名有效的 App：通过 `SMAppService.agent` 注册 [com.naijoug.loom.loomd.plist](../../src/macOS/Packaging/com.naijoug.loom.loomd.plist)，需要用户在「登录项与扩展」批准。
2. 注册失败（例如临时签名）、开发构建或独立 CLI：直接启动 `Contents/Library/LaunchServices/loomd` 或同目录的 `loomd`。这种方式下重启电脑后需打开 Loom 才会恢复后台服务。
