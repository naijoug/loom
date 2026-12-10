# SwiftUI 第三轮：终端页重做与模型输出排版

2026-12-09 · 已提交 `9f0a46d`。承接 [09:10 设计系统](09:10-swiftui-design-system.md)。只改 `App/` 视图层，不改 LoomCore、CLI、daemon。

## 1. 现状问题

- 终端页仍是「左侧表单 + 右侧终端」的设置式布局：新建表单占据一整列，会话列表挤在表单下方，终端区域用系统文本背景，与应用风格不一致。
- 回答渲染只支持段落、标题、引用和代码块：列表靠替换为「•」字符，表格、任务列表、分隔线、提示块（`> [!NOTE]`）都按原文显示；代码块没有高亮，diff 无法区分增删；行内代码与链接没有样式。

## 2. 终端页

- **结构**：页头（标题、会话数、「新建」按钮）→ 会话标签栏 → 内容区。
- **会话标签栏**：每个会话一枚标签（Agent 图标、名称、目录名、状态点；已退出的标签变淡），末尾「+」回到启动页。标识保留 `terminal-session-<id>`。
- **启动页**（未选择会话时）：选择 Agent 的卡片（图标、名称、可执行文件、是否支持登录），工作目录选择（独立目录或项目），选项行（Claude Code 状态钩子开关），主操作「新建终端」（`terminal-new`）与「登录」（`terminal-login`）。
- **终端区**：深色终端卡片，顶部细工具条显示目录、状态、「断开」（`terminal-detach`）、「结束进程」。终端本体使用固定深色配色、等宽字体与强调色光标，明暗模式一致。
- 当前选择的会话保存在 `Workspace`，离开页面再回来时自动重新接入。

## 3. 模型输出排版（`App/AnswerText.swift`）

把逐行拼接改为块级解析，每种格式对应一个组件：

| Markdown | 展现形式 |
| --- | --- |
| 标题 1–3 | 分级字号；一级标题下方加分隔线 |
| 无序 / 有序列表（可嵌套） | 独立的符号列与正文列，缩进按层级；有序列表数字右对齐 |
| 任务列表 `- [ ]` / `- [x]` | 勾选框图标，完成项变淡 |
| 引用 | 左侧强调色竖条 |
| 提示块 `> [!NOTE]` 等 | 带图标与色调的卡片（NOTE / TIP / IMPORTANT / WARNING / CAUTION） |
| 表格 | 圆角表格卡片：表头底色、按分隔行对齐、斑马纹、超宽时横向滚动 |
| 代码块 | 语言标签、复制、简单语法高亮（关键字、字符串、注释、数字）；多于 3 行显示行号 |
| `diff` 代码块 | 新增行绿底、删除行红底、`@@` 段落行强调色 |
| `shell` / `bash` / `console` | 终端风格深色块 |
| 分隔线 | 1px 分隔 |
| 行内代码、链接、粗体 | 行内代码等宽浅底；链接强调色；`loom-src` 链接仍交给 Research 源码面板 |

流式输出时未闭合的代码块按已收到内容显示。

## 4. 验证

`swift build`、`xcodebuild … test`（离线 UI 用例）、`swift test`、`scripts/debug.sh build`；终端页、Markdown 样例截图存 `.designs/ui-redesign-3/`。测试标识不变；若变更须同步测试并在此记录。

## 5. 实施记录

- 终端页：页头副标题显示运行中与总会话数，有会话时页头提供「新建终端」；会话标签为 `TabButtonStyle`，已退出的标签半透明；启动页 Agent 卡片标识为 `terminal-agent-<agent>`；登录按钮旁显示将运行的命令（如 `claude auth login`）。状态 `unknown` 在界面显示为「运行中」。终端配色在 `TerminalColors` 中固定，卡片整体使用深色外观。
- `Workspace.terminal` 保存当前会话；离开再回到终端页时直接重新接入，测试中原有的「点击会话标签」分支仍兼容。
- Markdown：解析在 `Markdown.parse`，渲染组件为 `HeadingView`、`ListBlock`、`CalloutView`、`TableBlock`、`CodeBlock`；高亮由 `Highlighter`（正则分词）完成，超过 40 000 字符的代码不着色。空行后出现不同类型的顶层列表项时拆为新列表。
- 验证（2026-12-09）：`xcodebuild … test` 8 通过、2 个需真实环境的用例跳过；`swift test` 22 项、1 项跳过；`swift build`、`scripts/debug.sh build` 通过。截图：`.designs/ui-redesign-3/1-markdown-structure.png`、`2-markdown-code.png`、`3-terminal-launcher.png`、`4-terminal-session.png`（Markdown 样例由临时测试替身输出，未入库）。
