# 输入框选择器重做

2026-12-10 · 已提交 `70f1cd8`。承接 [09:58 Agent 皮肤](../2026-12-09/09:58-swiftui-agent-skins.md)。

## 1. 问题

用户截图反馈：输入框底部的 Agent、模型、权限三个控件「完全不太行」，模型应该可以选择；空白占位页不需要切换 Agent。

- Agent 与权限使用系统 `Menu`，弹出的是原生菜单，只有名称，没有说明，与 Loom 自定义组件风格不一致。
- 模型是一个 96pt 宽的自由文本框，外观像禁用的标签，用户看不出可以输入，也无法得知可用模型。
- 新对话空白页与输入框各有一个 Agent 选择，重复。

## 2. 模型来源

| Agent | 来源 | 说明 |
| --- | --- | --- |
| Codex | `codex app-server` 的 `model/list`（本机 0.175.0 实测返回 `data[].model`、`displayName`、`hidden`、`isDefault`） | 新增 `LocalAgentSettings.codexModels()`，在 daemon 中运行，15 秒超时，过滤 hidden |
| OpenCode | 已有 `opencode models --standalone` | 不变 |
| ACP | 已有 `acp.models` | 不变 |
| Claude Code | CLI 无列表命令；`claude --help` 说明 `--model` 接受别名（fable、opus、sonnet）或完整模型名 | 提供别名 fable / opus / sonnet / haiku，并允许输入完整名称 |

daemon 的 `agent.models` 增加可选 `agent` 参数，缺省仍为 OpenCode，旧客户端不受影响。

## 3. 界面

- 新增自定义弹出面板（SwiftUI popover，附着在控件上，不是新窗口），三个控件共用：标题、行（图标、名称、说明、选中勾）、底部说明。
- Agent：每行显示 Agent 小图标、名称和默认模型。
- 模型：首行「默认」（显示 Agent 设置中的默认模型，未设置时为「Agent 默认」）；下面是读取到的模型列表，超过 8 个时显示搜索框；读取中显示进度，失败显示原因；底部可输入自定义模型名。列表按 Agent 缓存在 `Workspace`。
- 权限：两行，分别说明只读与可编辑的含义（ACP 为未授权 / Agent 自身权限）。
- 空白页移除 Agent 选择卡片，保留当前 Agent 的大图标；`AgentPicker` 不再使用，删除。
- UI 测试中 `turn-write` 由菜单按钮改为按钮，选项改用 `write-mode-read` / `write-mode-write` 标识。

## 4. 验证

`swift test`、`swift build`、`scripts/debug.sh build`、Xcode UI 测试；截图放 `.designs/composer-pickers/`；重新安装到 `/Applications`。

## 5. 实施记录

- `Sources/LoomCore/OpenCode.swift`：新增 `codexModels()`，`initialize` → `initialized` → `model/list`（最多 5 页游标），过滤 `hidden`。
- `Sources/LoomCore/DaemonHost.swift`：`agent.models` 读取可选 `agent` 参数。`DaemonClient.models` 覆盖 Codex、OpenCode、Claude 别名和 ACP。
- `App/ComposerPickers.swift`（新）：`ChipPicker`、`PickerPanel`、`PickerRow`、`PickerList`，以及项目、Agent、模型、权限四个选择器。popover 中裸 `ScrollView` 高度会塌缩为零，长列表改用固定高度。
- `App/Composer.swift` 改用新选择器；`App/ConversationView.swift` 空白页去掉 Agent 卡片；`App/AgentSkin.swift` 删除 `AgentPicker`。
- `App/SettingsPage.swift`：Agent 设置的默认模型列表也覆盖 Codex 与 Claude Code。
- UI 测试改为点击 `turn-write` 按钮和 `write-mode-write` 行。

验证：

- `swift test` 22 项通过（1 项按设计跳过）；`swift build`、`scripts/debug.sh build` 通过。
- Xcode UI 测试 10 项，8 项通过，2 项可选真实环境测试跳过。
- 临时 profile 中 `loom agent models codex|claude|opencode` 分别返回本机 Codex 模型、四个 Claude 别名和 OpenCode 模型。
- Release 版重新安装到 `/Applications/Loom.app`，截图见 `.designs/composer-pickers/`：Codex 模型面板列出本机模型，选择后芯片显示模型名；切换 Agent 时模型重置为默认。
- 未验证：选择模型后实际发送一条消息（需要真实账号额度）。
