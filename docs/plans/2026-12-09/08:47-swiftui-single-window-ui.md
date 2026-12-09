# SwiftUI 界面重构：单窗口与页内交互

2026-12-09 · 已在工作树实现，待用户审阅。只改 `App/` 视图层与 UI 测试选择器，LoomCore、CLI 和 daemon 行为不变。

## 1. 问题

- 布局粗糙：标题区过大，输入框是无边框的纯文本框，问答之间只有分隔线，工具活动、状态和引用缺少层次。
- 中英文混排：按钮、占位符、状态混用 Send / Retry / 允许 等。
- 弹窗过多：Agent 设置和终端是独立窗口；写入确认、模型测试确认用系统对话框；工具审批、源码查看、默认模型、添加 ACP 用 sheet；错误用 alert。

## 2. 方案

- **单窗口**：`Window` 场景取代 `WindowGroup`、`Window("终端")` 与 `Settings`。`Workspace.page` 决定详情区显示 Chat/Research、终端或 Agent 设置。⌘N 新对话，⌘, 打开设置，⌘1–⌘4 切换页面。
- **侧栏**：Chat、Research、终端导航；对话按项目分组，可搜索；底部是 Agent 设置及可用数量。
- **对话页**：紧凑标题与 Agent/项目/模型标签；问题为右侧气泡，回答带 Agent 头像，工具活动可折叠，状态徽标，复制按钮；Markdown 段落、标题、列表、引用块与代码块（含复制）分块渲染。
- **输入框**：卡片式，随内容增高；新对话在上方选择项目、Agent 与模型；圆形发送／停止按钮（⌘↩、⌘.）。
- **权限模式**：「允许本回合修改项目」复选框改为权限菜单，只列出所选 Agent 支持的模式（只读、可编辑 · 逐项审批、可编辑 · 本回合授权，或通用 ACP 的「Agent 自身权限」）。可编辑模式只作用于下一条消息，发送前仍有一次页内确认，发送后恢复只读。
- **页内交互**：写入确认为输入框上方的确认条；工具审批为输入框上方的卡片（终端与设置页显示在页面底部）；Research 源码在窗口右侧 inspector 中显示；默认模型、测试模型确认、添加 ACP 都在设置页内展开；错误以顶部提示条显示。仍保留系统文件选择面板。
- **终端页**：左列为新建表单和会话列表（状态点），右侧为终端与断开／结束进程。离开页面即断开显示，进程继续在 loomd 中运行。

## 3. 测试选择器变更

| 原选择器 | 新选择器 |
|---|---|
| `buttons["Send"]` / `buttons["Stop"]` | `buttons["send"]` / `buttons["stop"]` |
| `checkBoxes["turn-write"]` | `menuButtons["turn-write"]` + 对应模式的 `menuItems` |
| `buttons["Done"]`（源码 sheet） | `buttons["source-done"]`（inspector 关闭） |
| `staticTexts["New research"]` | `staticTexts["新研究"]` |
| ⌘W 关闭设置窗口 | 点 `section-chat` 回到 Chat |
| `windows["终端"]`、关闭终端窗口 | `windows.firstMatch`，点 `section-chat` 离开终端页 |

其余标识（`section-*`、`conversation-*`、`turn-write`、`turn-confirm`、`approval-*`、`agent-settings`、`open-terminals`、`enable-*`、`options-*`、`acp-*`、`terminal-*`）保持不变。

## 4. 验证

- `swift build`、`swift test`、`scripts/debug.sh build`。
- `xcodebuild … test` 运行 LoomUITests（离线 fixture）。
- 用离线 fixture 生成的演示资料逐页截图，存于 `.designs/ui-redesign/`。
