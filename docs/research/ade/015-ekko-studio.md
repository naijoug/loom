# Ekko Studio

[EKKOLearnAI/ekko-studio](https://github.com/EKKOLearnAI/ekko-studio) @ [`3fec2a6`](https://github.com/EKKOLearnAI/ekko-studio/tree/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7)（2026-12-10）· 11.9k ★ · TypeScript（Node 服务 + Socket.IO、Web 客户端、桌面外壳、手机端）· 许可见仓库 LICENSE

> **初查记录（2026-12-10）**　按固定提交通过 GitHub API 读取 README、`docs/native-coding-agents.md` 和文件树。数据目录变量仍叫 `HERMES_WEB_UI_HOME`，项目可能由 Hermes Agent 的 Web UI 发展而来。

## 定位

多 Agent「工作室」：单聊、群聊（多个 Agent 同处一个房间）、可视化工作流（节点之间有条件路由、循环和审批关口）、BOT 助手、IM 渠道、计划任务。可在桌面或 Web 打开，也可自托管（npm / Docker），手机端跟进同一工作。

## 功能全景与技术架构

**Studio 客户端 → Koa 路由与执行管理器 → Agent 适配器 → 运行记录**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 单聊与群聊 | 选择内置助手或注册的 Coding Agent，群聊可向多个成员提供消息和附件。各 Agent 的可用平台、认证方式和模型目录不同，创建前要做环境检查。 | [项目说明](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/README.md) · [native-coding-agents](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/docs/native-coding-agents.md) |
| 编码工具 | Qwen Code、Kimi、CodeBuddy 等作为运行目标注册，ACP 适配路径负责回合启动、权限选项和停止。文件预览与工具结果、用量统计是独立视图。 | [native-coding-agents](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/docs/native-coding-agents.md) |
| 流程画布 | 用节点和有向边描述工作。可导入预览、确认或取消，保存定义后还可导出。执行前检查 Agent 和技能依赖、条件分支、汇合和循环上限。 | [workflow](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/docs/workflow.md) |
| 运行控制 | 服务端提供立即运行、按周期调度、查看历史、停止、节点审批及从指定节点重跑。旧版画布说明仍称执行未接入，此处按下方路由、控制器和执行管理器修正。 | [workflow](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/docs/workflow.md) |
| 扩展与渠道 | 插件中心负责安装与管理，BOT、消息渠道和定时任务提供对话外入口。群聊设计稿里尚待实施的增强不计入当前功能。 | [项目说明](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/README.md) · [jev-group-chat-workflow](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/docs/planning/jev-group-chat-workflow.md) |

### 运行路径与状态归属

Vue 页面提交定义，Koa 接口把流程定义、定时设置与运行实例分开。控制器验证参数并预检，管理器编译执行图、调度节点并等待结果，必要时暂停给人决定。协议适配器处理具体 Agent 进程，不负责流程图调度。

**源码入口**　[运行时注册](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/coding-agents/services/registry/native-agents.ts) · [ACP驱动](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/coding-agents/services/runtime/acp-chat-turn.ts) · [图执行](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/studio/services/workflow/manager.ts) · [群聊输入](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/client/src/stores/hermes/group-chat.ts) · [计划历史](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/hermes/controllers/cron-history.ts) · [插件管理](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/studio/services/plugins/manager.ts) · [运行路由](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/studio/routes/workflows.ts) · [控制器预检](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/studio/controllers/workflows.ts)

## 把 ACP 选项转成能安全点击的按钮

不同 Agent 返回的选项并不一致。实现按 kind 寻找一次允许、总是允许和拒绝，并把实际可用的选项传给审批界面。只有拒绝可用时可以直接返回对应 ID。

适配层校验选项 ID 非空且不重复。详情展示截到 16000 字符，原始输入缺失或被截断时不构造可复用的操作标识。会话内允许在协议侧返回一次允许的 ID。无法映射的选择返回空值。

**Loom 验收建议**　给两个不同命令相同标题，再发送超长参数和重复选项 ID。界面不能用截断文字作为长期授权依据，也不能凭按钮位置猜协议值。

文档与实现　[native-coding-agents.md](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/docs/native-coding-agents.md) · [permission.ts L5](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/coding-agents/protocol/acp/permission.ts#L5) · [acp-chat-turn.ts L46](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/coding-agents/services/runtime/acp-chat-turn.ts#L46)

[检索该产品的文档](../sources.html#a15) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Web 客户端、桌面外壳、手机 |
| U2 后台 | Node 服务 |
| U3 与本机 Agent 的通信 | 每个 Agent 一个适配目录；公共 ACP；可按会话隔离配置目录 |
| U4 / U5 状态与审批 | 原生事件管生命周期，代理事件管用量 |
| U6 客户端与后台 | Socket.IO |
| U7 存储 | SQLite |

### 实现细节

- `packages/server`（约 900 个文件）：每次运行经 Socket.IO `/chat-run` 分派给选中的运行时适配器；会话存在自建的 SQLite 中。
- **原生编码 Agent 注册**：每个 Agent 一个 `coding-agents/services/<id>/` 目录，负责自己的定义、配置和环境要求；可复用的 ACP 在 `protocol/acp/`，进程生命周期和私有文件工具在 `services/runtime/`。[docs/native-coding-agents.md](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/docs/native-coding-agents.md)
- **scoped 与 global 两种启动方式**：global 用 CLI 自己的配置和登录；scoped 为每个会话设置独立的配置目录（如 `QWEN_HOME`、`KIMI_CODE_HOME`、`CODEBUDDY_CONFIG_DIR`、`COPILOT_HOME`），让并发会话互不覆盖对方的模型设置。上游凭据留在服务端代理，原生运行时文件里只有一个本地代理令牌；用量由代理事件记录，聊天与工具生命周期由原生事件负责，避免消息重复或提前结束。

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ | **多 Agent 运行时**：Claude Code、Codex、Pi、OpenCode、Qwen、Kimi、Copilot CLI、Cursor、Antigravity 等，内置 Agent Manager 安装与更新；**发送前选择 Agent、工作区、权限模式**：并记住上次的选择 | 已有（检测与启用）；安装更新不适用；已有 |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | **任务卡片**：实时步骤进度、审批、澄清问题 | 部分已有 |
| B4 | 工具审批与权限档位 | ✓ | — | — |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ✓ | — | — |
| B8 | 内置终端 | ✓ | **Web 终端、文件浏览器、Agent 浏览器**： | 部分已有（终端页） |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A14 | **每回合用量**（A14 用量与额度） | Token、缓存命中、估算费用、生成速度；部分运行时显示上下文用量与压缩 | A14：001、002、007、010、013、014、017、019 | 可借鉴 |
| A18 | **会话搜索**（A18 全局搜索） | Ctrl+K 搜索本地会话库 | A18：010、017 | 可借鉴 |
| A25 | **可视化工作流**（A25 多 Agent 编排、团队、工作流） | 有向边、条件、成功 / 失败路由、循环、审批关口 | A25：001、002、003、004、010、011、013、014 | 不适用（当前） |
| A26 | **群聊**（A26 Agent 间消息） | 多个 Agent 在同一房间对话 | A26：003、004 | 不适用 |
| A31 | **按会话隔离配置目录**（A31 并发配置隔离与多账号） | scoped 模式为每个会话设置独立配置目录，见「底层与通信」 | A31：001 | 可借鉴 |
| A32 | **插件中心**（A32 插件 / 扩展） | 增加 Agent、工具、页面 | A32：003、008、012、017 | 不适用 |
| A33 | **Web、自托管与手机**（A33 远程、Web、手机访问） | 桌面或 Web 打开，npm / Docker 自托管，手机端跟进 | A33：001、003、004、005、006、007、008、010、011、012、013、014、017 | 不适用（当前） |
| A34、A24 | **BOT 助手、IM 渠道、计划任务**（A34 IM 渠道；A24 定时任务与事件自动化） | 10 个平台 | A34：003、010；A24：001、002、003、004、008、009、010、011、012、013、014、018 | 不适用 |
| A36 | **生成文件预览**（A36 内置浏览器与预览） | HTML、PDF、Office、图片、Markdown | A36：003、004、005、008、010、011、012、013、018 | 可借鉴（低优先级） |

## 值得参考的实现

- **按会话隔离配置目录**：并发会话修改模型不会相互覆盖。Loom 若允许每个会话选择不同模型，又需要写 CLI 配置，可以采用同样方法；t3code 的多个 `CLAUDE_CONFIG_DIR` 实例是同一思路。
- **用量与生命周期分两条来源**，避免重复计数或过早判定结束。
- **每个 Agent 一个目录**，公共的 ACP 和进程管理单独放。与 Loom `Adapters.swift` 的组织方式可以对照。

## 不宜照搬

- 服务端代理持有上游凭据，并以自托管 Web 方式暴露：Loom 不代理模型请求。
- 工作室与 IM 机器人形态离 Loom 定位较远。
