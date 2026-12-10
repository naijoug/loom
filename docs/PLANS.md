# Loom 实施计划

## 2026-12-10

- [06:56-permission-modes-terminal-polish.md](plans/2026-12-10/06:56-permission-modes-terminal-polish.md) — 已提交 `c2536df`：Chat 权限改为问我 / 自动审核 / 全部授权三档，重做新建终端页与运行动画。
- [05:45-composer-pickers.md](plans/2026-12-10/05:45-composer-pickers.md) — 已提交 `70f1cd8`：输入框项目、Agent、模型、权限改为自定义弹出面板，模型可从本机列表选择；空白页去掉 Agent 选择。
- [05:20-installed-app-helper-fallback.md](plans/2026-12-10/05:20-installed-app-helper-fallback.md) — 已提交 `19ce0c2`：临时签名的安装版无法注册 LaunchAgent 时，直接启动包内 loomd。

## 2026-12-09

- [09:58-swiftui-agent-skins.md](plans/2026-12-09/09:58-swiftui-agent-skins.md) — 已提交 `9f0a46d`：每个 Agent 的图标、小徽标与配色皮肤，选择与使用时界面随 Agent 换色。
- [09:31-swiftui-terminal-and-markdown.md](plans/2026-12-09/09:31-swiftui-terminal-and-markdown.md) — 已提交 `9f0a46d`：终端页改为启动页加会话标签，模型输出按格式分组件排版（列表、表格、提示块、代码高亮、diff）。
- [09:10-swiftui-design-system.md](plans/2026-12-09/09:10-swiftui-design-system.md) — 已提交 `9f0a46d`：自定义设计系统、侧栏重做、窗口比例，以及 Research 报告与源码左右对照。
- [08:47-swiftui-single-window-ui.md](plans/2026-12-09/08:47-swiftui-single-window-ui.md) — 已提交 `631789e`：单窗口导航，设置与终端改为页面，审批、确认、源码查看改为页内交互，统一中文界面。

## 2026-12-02

- [18:39-swift-agent-runtime.md](plans/2026-12-02/18:39-swift-agent-runtime.md) — P0、P1 已推送，P2–P4 已在工作树实现。第 9–13 节记录环境、审批、后台接续、资料库回退、原生终端及 ACP 验收。
- [04:58-swift-native-chat-research.md](plans/2026-12-02/04:58-swift-native-chat-research.md) — 已完成审查修复；真实 Codex 和 Claude Code 均通过 Chat、只读 Research 与追问，回归记录见第 8 节。

[Herdr、Orca、Paseo 源码对照与 Loom 原生发现方案](research/local-agent-discovery.md) 记录已实现的免填路径交互，和设计取舍；登录环境以最新 P0 验收记录为准。

[ADE 产品调研](research/ade-products.md) 按 GitHub 星数排名同类产品，并对其中 19 个逐个阅读源码（笔记在 [research/ade/](research/ade/)），汇总了跨产品功能矩阵和对 Loom 的启示，供后续迭代排期参考。
