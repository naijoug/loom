# Ekko Studio

[EKKOLearnAI/ekko-studio](https://github.com/EKKOLearnAI/ekko-studio) @ [`3fec2a6`](https://github.com/EKKOLearnAI/ekko-studio/tree/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7)（2026-12-10）· 11.9k ★ · TypeScript（Node 服务 + Socket.IO、Web 客户端、桌面外壳、手机端）· 许可见仓库 LICENSE

> 按固定提交通过 GitHub API 读取 README、`docs/native-coding-agents.md` 和文件树。数据目录变量仍叫 `HERMES_WEB_UI_HOME`，项目可能由 Hermes Agent 的 Web UI 发展而来。

## 定位

多 Agent「工作室」：单聊、群聊（多个 Agent 同处一个房间）、可视化工作流（节点之间有条件路由、循环和审批关口）、BOT 助手、IM 渠道、计划任务。可在桌面或 Web 打开，也可自托管（npm / Docker），手机端跟进同一工作。

## 架构

- `packages/server`（约 900 个文件）：每次运行经 Socket.IO `/chat-run` 分派给选中的运行时适配器；会话存在自建的 SQLite 中。
- **原生编码 Agent 注册**：每个 Agent 一个 `coding-agents/services/<id>/` 目录，负责自己的定义、配置和环境要求；可复用的 ACP 在 `protocol/acp/`，进程生命周期和私有文件工具在 `services/runtime/`。[docs/native-coding-agents.md](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/docs/native-coding-agents.md)
- **scoped 与 global 两种启动方式**：global 用 CLI 自己的配置和登录；scoped 为每个会话设置独立的配置目录（如 `QWEN_HOME`、`KIMI_CODE_HOME`、`CODEBUDDY_CONFIG_DIR`、`COPILOT_HOME`），让并发会话互不覆盖对方的模型设置。上游凭据留在服务端代理，原生运行时文件里只有一个本地代理令牌；用量由代理事件记录，聊天与工具生命周期由原生事件负责，避免消息重复或提前结束。

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 多 Agent 运行时 | Claude Code、Codex、Pi、OpenCode、Qwen、Kimi、Copilot CLI、Cursor、Antigravity 等，内置 Agent Manager 安装与更新 | 已有（检测与启用）；安装更新不适用 |
| 发送前选择 Agent、工作区、权限模式 | 并记住上次的选择 | 已有 |
| 每回合用量 | Token、缓存命中、估算费用、生成速度；部分运行时显示上下文用量与压缩 | 可借鉴 |
| 任务卡片 | 实时步骤进度、审批、澄清问题 | 部分已有 |
| 会话搜索 | Ctrl+K 搜索本地会话库 | 可借鉴 |
| 生成文件预览 | HTML、PDF、Office、图片、Markdown | 可借鉴（低优先级） |
| 群聊 | 多个 Agent 在同一房间对话 | 不适用 |
| 可视化工作流 | 有向边、条件、成功 / 失败路由、循环、审批关口 | 不适用（当前） |
| BOT 助手、IM 渠道、计划任务 | 10 个平台 | 不适用 |
| Web 终端、文件浏览器、Agent 浏览器 | | 部分已有（终端页） |
| 插件中心 | 增加 Agent、工具、页面 | 不适用 |

## 值得参考的实现

- **按会话隔离配置目录**：并发会话修改模型不会相互覆盖。Loom 若允许每个会话选择不同模型，又需要写 CLI 配置，可以采用同样方法；t3code 的多个 `CLAUDE_CONFIG_DIR` 实例是同一思路。
- **用量与生命周期分两条来源**，避免重复计数或过早判定结束。
- **每个 Agent 一个目录**，公共的 ACP 和进程管理单独放。与 Loom `Adapters.swift` 的组织方式可以对照。

## 不宜照搬

- 服务端代理持有上游凭据，并以自托管 Web 方式暴露：Loom 不代理模型请求。
- 工作室与 IM 机器人形态离 Loom 定位较远。
