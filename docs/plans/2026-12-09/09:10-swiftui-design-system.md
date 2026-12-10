# SwiftUI 第二轮：自定义设计系统与 Research 对照阅读

2026-12-09 · 已提交 `9f0a46d`。承接 [08:47 单窗口重构](08:47-swiftui-single-window-ui.md)（提交 `631789e`）。只改 `App/` 视图层与 UI 测试，不改 LoomCore、CLI、daemon。

## 1. 现状问题

- 视觉不统一：系统蓝、系统按钮（bordered / borderedProminent / borderless）、系统侧栏材质与自绘卡片混用，尺寸和圆角不一。
- 侧栏：高亮是半透明系统蓝，搜索框来自 `.searchable`，Chat / Research 与「终端」并列为同级导航，层级不清。
- 比例：默认窗口 1180×760、侧栏 250，阅读列 780 偏宽，Research 源码放在系统 inspector 中，面板窄且与报告割裂。
- Research 仍沿用聊天气泡，不像可对照阅读的报告。

## 2. 设计系统（`App/Theme.swift`）

- **色板**：自定义明暗双色，`canvas`（主区）、`sidebar`（侧栏，比主区略深）、`surface`（卡片）、`elevated`（浮层）、`line`（1px 分隔）、`text / textSecondary / textTertiary`。品牌色 `accent` 为靛蓝（明 #5B5BD6，暗 #8B8BF5），不跟随系统强调色；语义色 `success / warning / danger`。
- **尺寸**：间距 4 / 8 / 12 / 16 / 24；圆角 8（控件）/ 12（卡片）/ 14（输入框）；控件高度 28，小号 24。
- **字体**：标题 19 semibold，页头 15 semibold，分区 12 semibold，正文 14（阅读区），界面 13，说明 11.5。
- **组件**：`LoomButtonStyle`（primary / secondary / ghost / danger，统一高度与圆角）、`IconButtonStyle`、`RowButtonStyle`、`SearchField`、`LoomFieldStyle`、`Card`、`MetaChip`、`StatusPill`、`TurnStatusBadge`、`NoticeBanner`。分段切换与侧栏行在 `WorkspaceView.swift` 内实现；开关沿用系统 switch，只换强调色。

## 3. 布局

- 窗口默认 1280×820，最小 900×560。侧栏 260（220–320），使用自定义背景而非系统材质。
- **侧栏**：顶部品牌与「新对话」；Chat / Research 分段切换；搜索框；按项目分组、可折叠的历史；底部固定「终端」「Agent 设置」。选中项为实底圆角块加强调色图标，悬停为浅底。
- **Chat**：阅读列 720，问题为右侧气泡，回答为全宽正文；输入框沿用卡片样式，统一到新组件。
- **Research**：左右对照。左侧为报告（每个问题一节：问题标题、报告正文、编号引用列表），右侧固定源码面板（约 45%），显示所选引用的文件路径、行号、校验状态和摘录，并列出全部引用供切换；未选择时展示引用索引。正文内的源码链接与引用列表都联动右侧面板。
- **设置 / 终端**：统一按钮、开关、卡片和间距。

## 4. 验证

`swift build`、`xcodebuild … test`（LoomUITests 离线用例）、逐页截图存 `.designs/ui-redesign-2/`。保留现有测试标识；如有变更，同步更新测试并在本文件记录。

## 5. 实施记录

- 设计令牌与组件实际放在 `App/Theme.swift`（替换旧 Theme），未新建 `Design.swift`。窗口改为隐藏标题栏，侧栏可用 ⌃⌘S 收起，收起后页头显示展开按钮。
- `ReferenceView.swift` 更名为 `ResearchView.swift`：报告列与源码面板之间有可拖动分隔条（报告占 38%–72%，默认 56%）；未选择引用时，源码面板列出全部引用，条目无障碍名称为「查看 」+ 引用 ID。
- 工具活动改为回答上方的可展开行；Composer 菜单改用 `.menuStyle(.button)` + `.buttonStyle(.plain)` 以显示自定义标签，`ControlLabel` 合并无障碍子元素，保持 `turn-write` 等标识唯一。
- 设置页与终端页使用 `PageHeader`、`card()`、`.loom(...)` 按钮和 `StatusPill`。
- 验证（2026-12-09）：`xcodebuild … test` 8 通过、2 个需真实环境的用例跳过；`swift test` 22 项、1 项跳过；`swift build`、`scripts/debug.sh build` 通过。截图：`.designs/ui-redesign-2/1-new-chat.png`、`2-settings.png`、`3-terminal.png`、`4-chat.png`、`5-research-source.png`。
