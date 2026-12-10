# SwiftUI 第四轮：Agent 图标与配色皮肤

2026-12-09 · 已提交 `9f0a46d`。承接 [09:31 终端与 Markdown](09:31-swiftui-terminal-and-markdown.md)。只改 `App/` 视图层。

## 1. 目标

每个本机 Agent 有自己的图标（大图标与小徽标）和配色皮肤。选择或使用某个 Agent 时，相关界面换成它的颜色，方便一眼区分正在和谁对话。

## 2. 调研（2026-12-09）

| Agent | 品牌观察 | Loom 皮肤 |
| --- | --- | --- |
| Claude Code | Anthropic 品牌色为赤陶橙 #D97757，配深色 #141413、米白 #FAF9F5（来源为 anthropics/skills 品牌指南的第三方转述，未在官方页面核实） | 橙色渐变，放射状星芒图形 |
| Codex | Codex 应用图标为蓝紫渐变上的 `>_` 终端符号（社区与媒体描述，无官方色值） | 蓝紫渐变，`>_` 图形 |
| OpenCode | 官方品牌页规定单色墨色、不改色、不加渐变 | 石墨单色，方框图形；暗色模式下前景变浅 |
| 通用 ACP | 无品牌 | 青绿渐变，节点连线图形 |

图标均为 SwiftUI `Shape` 自绘的简化图形，不复制官方 Logo 文件，也不下载外部资源。

## 3. 设计

- `AgentSkin`：主色（明暗两套，可用于文字）、渐变两色、浅底色、图形。`Agent.skin` 提供四种皮肤，`Agent.tint` 改为皮肤主色。
- 组件：`AgentAvatar`（渐变圆角方块 + 白色图形，带高光）、`AgentBadge`（小徽标，用在侧栏、标签和芯片）、`AgentMark`（只有图形，用在菜单图片）。
- 环境值 `\.agentSkin`：Chat / Research 页面按会话 Agent（新会话按所选 Agent）注入，影响用户气泡底色、Agent 名称、输入框焦点边框、发送按钮、研究问题编号、引用高亮与思考指示。
- 选择 Agent 的地方：新会话空状态显示 Agent 选择卡片（`pick-agent-<agent>`），选中卡片使用该皮肤；输入框 Agent 菜单项带图标；终端启动页卡片与终端光标使用皮肤色。
- 侧栏历史、会话标签、设置行使用小徽标或大图标。

## 4. 验证

`swift build`、`xcodebuild … test`、`swift test`、`scripts/debug.sh build`；截图存 `.designs/ui-redesign-4/`。

## 5. 实施记录

- 新文件 `App/AgentSkin.swift`：`AgentSkin`（loom / claude / codex / opencode / acp）、`AgentGlyph`、`AgentAvatar`、`AgentBadge`、`SkinTile`、`AgentChip`、`AgentPicker`、`SkinButtonStyle`（`.skin()`）、`Agent.menuIcon`（`ImageRenderer` 渲染菜单图标）与 `Workspace.activeAgent`。旧的 `Agent.symbol` 与 `Theme.swift` 中的 `AgentAvatar` 已移除，`Palette.dynamic` 改为模块内可见。
- Chat / Research 注入 `\.agentSkin`：用户气泡、Agent 名称、输入框焦点边框、发送按钮、研究问题编号随会话 Agent 变色；新会话空状态显示所选 Agent 的大图标与选择卡片。
- 侧栏历史与终端标签改用小徽标；终端启动页标题图标、选中卡片、目录单选、「新建终端」按钮、终端顶部色条与光标使用所选 Agent 的颜色；设置页开关使用 Agent 主色。
- 验证（2026-12-09）：`swift test` 22 项、1 项跳过；`swift build`、`scripts/debug.sh build` 通过。`xcodebuild … test` 两次在启动前失败：测试运行器开启 Automation Mode 超时，`automationmodetool` 显示本机需要用户认证才能开启，未进入任何用例；用户在本机认证后重跑，8 通过、2 个需真实环境的用例跳过。截图：`.designs/ui-redesign-4/1-new-chat-claude.png`、`2-new-chat-codex.png`、`3-chat-claude.png`、`4-terminal-claude.png`、`5-settings.png`。
