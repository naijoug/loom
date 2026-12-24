# Loom 实施计划

每份计划按 `<YYYY-MM-DD>/<HH:MM>-<主题>.md` 存放，最新在前。2026-12-10 目录重整之前的记录使用旧路径：`Sources/LoomCore` → `src/Core/LoomCore`，`App/` → `src/macOS/App`，`Tests/Fixtures` → `src/TestSupport/Fixtures`，完整对照见[目录重整](2026-12-10/08:56-project-restructure.md)第 3 节。当前架构见 [docs/architecture](../architecture/README.md)。

## 2026-12-23

- [11:30-daily-tool.md](2026-12-23/11:30-daily-tool.md) — 已提交（`db67aed` 至本轮最后一次提交）：让 Loom 成为日常工具。黄金比例窗口、worktree、资料库与新的 Research、计划页，并用 Loom 驱动真实 Codex 完成一次开发和一次网页调研。验证结果与未验证项见第 5 节。
- [09:53-self-development-loop.md](2026-12-23/09:53-self-development-loop.md) — 已提交（`571edb8`）：让 Loom 能用来开发 Loom。撤销回合、diff 行评论、提交所选文件、项目检查与自动修复，回合时限从 5 分钟改为 1 小时，Claude Code 收到项目规则；同时整理各页 UI。验证结果与未验证项见第 5 节。

## 2026-12-15

- [08:30-loom-bot.md](2026-12-15/08:30-loom-bot.md) — MVP 已实现：参照 Grok Bot 与个人 Agent 调研的常驻助理。引擎可选 Loom Agent 或本机 Agent，SOUL / USER / MEMORY 合成为 AGENTS.md、CLAUDE.md，`loomd` 定时任务，CLI `loom bot …`，App 侧栏 Bot、记忆与任务面板、菜单栏「问 Bot」。
- [15:05-loom-agent-providers.md](2026-12-15/15:05-loom-agent-providers.md) — 已在工作树实现，Loom Agent 为默认 Agent，`loom agent run` 一次性运行，支持 pi 格式的 skill 与提示模板（第 6 节含 pi 对照），以及 pi 式上下文压缩与 `/compact`（第 7 节）、回合中引导 `run.steer`（第 8 节）。首轮：自带的 Loom Agent（参照 pi 的最小循环，工具 Read/LS/Grep/Edit/Write/Bash）与模型服务商（OpenAI Chat Completions、Anthropic Messages 两种协议，预设 DeepSeek、OpenAI、Gemini、Anthropic、OpenRouter、本机中转、Ollama）。界面五套方案待选。

## 2026-12-14

- [17:31-release-and-updates.md](2026-12-14/17:31-release-and-updates.md) — 草案：统一版本号、Release 签名公证与 DMG、随包 CLI、Sparkle 更新、升级后安全切换 `loomd`、CI 发布。已定 Developer ID + GitHub Releases + Sparkle。T1（统一版本号）、T3（随包 CLI）、T5（升级后切换 `loomd`）已在工作树实现（2026-12-15，见[实施记录](2026-12-14/17:31-release-and-updates.md#8-实施记录2026-12-15t1t3t5)）；T2（签名打包脚本）、T4（Sparkle 更新）已实现，本机更新测试通过，`0.1.0 (1)` 已公证并发布为 GitHub Release v0.1.0（2026-12-17，见[实施记录](2026-12-14/17:31-release-and-updates.md#9-实施记录2026-12-17t2t4)）；`0.1.1 (2)` 已发布为 v0.1.1，并实测从 0.1.0 升级（2026-12-23，见[实施记录](2026-12-14/17:31-release-and-updates.md#10-实施记录2026-12-23发布-v011)）；`0.1.2 (3)` 已发布为 v0.1.2（2026-12-23，见[实施记录](2026-12-14/17:31-release-and-updates.md#11-实施记录2026-12-23发布-v012)）；`0.1.3 (4)` 修复未获登录项允许时无法启动后台服务，已发布为 v0.1.3（2026-12-23，见[实施记录](2026-12-14/17:31-release-and-updates.md#12-实施记录2026-12-23发布-v013)）；T6（CI 自动发布）未开始。
- [UI 评审与优化](../../.designs/review-2026-12-14/README.md) — 截图、自测和 P0–P3 建议。P0（已确认问题）与 P1（工具分组、可读审批卡、会话级允许、回合改动）已提交 `3c87ad5`，应用图标已提交 `156f58c`，P2–P3 待确认。

## 2026-12-12

- [00:43-loom-optimization-roadmap.md](2026-12-12/00:43-loom-optimization-roadmap.md) — 优化实施总计划，第一阶段进行中。首批已实现 Chat 重试、权限与审批隔离、项目继承和草稿保护，两项专项 UI 测试通过。已有 Chat 换模、工具卡片、分页与增量订阅已实现。

## 2026-12-11

- [23:39-chat-core-experience.md](2026-12-11/23:39-chat-core-experience.md) — 第一阶段详细计划，[实施记录](2026-12-11/23:39-chat-core-experience.md#8-实施记录)。1a、1b 已提交（`0c317c9`、`0c28f6e`），同时完成了旧工具标签去重和基础滚动跟随。任务 2–6 已实现换模、工具卡片、历史分页和流式增量更新。阅读位置与 Markdown 缓存已提交（`3bca405`），真实 Agent 验收待做。

## 2026-12-10

- [09:23-turn-changes-undo.md](2026-12-10/09:23-turn-changes-undo.md) — 路线图 3.1–3.3。只读部分已提交 `3c87ad5`（2026-12-14，见[实施记录](2026-12-10/09:23-turn-changes-undo.md#7-实施记录2026-12-14只读部分)）：私有 git 快照、`turn.changes`、改动面板；按文件撤销与 diff 行评论于 2026-12-23 在工作树实现，见[自我迭代计划](2026-12-23/09:53-self-development-loop.md)。
- [09:23-usage-and-errors.md](2026-12-10/09:23-usage-and-errors.md) — 已实施：路线图 1.4–1.5。`turn_metrics` 表记录耗时、token 与费用，错误归为固定类别并给出处理按钮。
- [09:23-attention-notifications.md](2026-12-10/09:23-attention-notifications.md) — 已实施（00fb067）：路线图 1.1–1.3。`loomd` 计算每个对话的「需要我」状态，App 据此发系统通知、显示 Dock 角标、排序侧栏，可选菜单栏。
- [08:56-project-restructure.md](2026-12-10/08:56-project-restructure.md) — 已在工作树完成：清理根目录遗留，代码移入 `src/Core`、`src/macOS`、`src/TestSupport`，文档收拢到 `docs/` 并新增架构文档与 iOS 规划。
- [08:50-ade-roadmap.md](2026-12-10/08:50-ade-roadmap.md) — 草案（已按目录重整修订）：从 ADE 调研中选取可用 Swift / SwiftUI 原生实现的功能，分八个阶段：注意力与用量、抽出 `LoomProtocol`、每回合改动与回退、worktree、回合控制、审批规则与会话资料、iOS 客户端、daemon 升级不中断。
- [06:56-permission-modes-terminal-polish.md](2026-12-10/06:56-permission-modes-terminal-polish.md) — 已提交 `c2536df`：Chat 权限改为问我 / 自动审核 / 全部授权三档，重做新建终端页与运行动画。
- [05:45-composer-pickers.md](2026-12-10/05:45-composer-pickers.md) — 已提交 `70f1cd8`：输入框项目、Agent、模型、权限改为自定义弹出面板，模型可从本机列表选择；空白页去掉 Agent 选择。
- [05:20-installed-app-helper-fallback.md](2026-12-10/05:20-installed-app-helper-fallback.md) — 已提交 `19ce0c2`：临时签名的安装版无法注册 LaunchAgent 时，直接启动包内 loomd。

## 2026-12-09

- [09:58-swiftui-agent-skins.md](2026-12-09/09:58-swiftui-agent-skins.md) — 已提交 `9f0a46d`：每个 Agent 的图标、小徽标与配色皮肤，选择与使用时界面随 Agent 换色。
- [09:31-swiftui-terminal-and-markdown.md](2026-12-09/09:31-swiftui-terminal-and-markdown.md) — 已提交 `9f0a46d`：终端页改为启动页加会话标签，模型输出按格式分组件排版（列表、表格、提示块、代码高亮、diff）。
- [09:10-swiftui-design-system.md](2026-12-09/09:10-swiftui-design-system.md) — 已提交 `9f0a46d`：自定义设计系统、侧栏重做、窗口比例，以及 Research 报告与源码左右对照。
- [08:47-swiftui-single-window-ui.md](2026-12-09/08:47-swiftui-single-window-ui.md) — 已提交 `631789e`：单窗口导航，设置与终端改为页面，审批、确认、源码查看改为页内交互，统一中文界面。

## 2026-12-02

- [18:39-swift-agent-runtime.md](2026-12-02/18:39-swift-agent-runtime.md) — P0、P1 已推送，P2–P4 已在工作树实现。第 9–13 节记录环境、审批、后台接续、资料库回退、原生终端及 ACP 验收。
- [04:58-swift-native-chat-research.md](2026-12-02/04:58-swift-native-chat-research.md) — 已完成审查修复；真实 Codex 和 Claude Code 均通过 Chat、只读 Research 与追问，回归记录见第 8 节。

[Herdr、Orca、Paseo 源码对照与 Loom 原生发现方案](../research/local-agent-discovery.md) 记录已实现的免填路径交互，和设计取舍；登录环境以最新 P0 验收记录为准。

[ADE 产品调研](../research/ade-products.md) 按 GitHub 星数排名同类产品，并对其中 19 个逐个阅读源码（笔记在 [research/ade/](../research/ade/)），汇总了跨产品功能矩阵和对 Loom 的启示，供后续迭代排期参考。

[Harness 调研](../research/harness-products.md) 按星数排名 Codex、OpenCode、pi、oh-my-pi、Codewhale（原 DeepSeek-TUI）等开源 Agent 本身，详细调研 19 个（笔记在 [research/harness/](../research/harness/)）；[功能报告](../research/harness-feature-report.md) 给出功能分层、横向与纵向对照、Loom 可用的接入路线，以及启示（用满 Codex app-server 已有方法、以通用 ACP 为扩展点、Queue / Steer、撤销、审批规则）。

[个人 Agent 产品调研](../research/personal-agent-products.md) 按同样方式排名 OpenClaw、Hermes Agent 等常驻型个人 Agent，详细调研 22 个（笔记在 [research/personal-agent/](../research/personal-agent/)）；[功能报告](../research/personal-agent-feature-report.md) 给出横向、纵向对比、综合排名和对 Loom 的启示（定时任务、持续目标、steer 规则、审批强化、iOS 配对等）。
