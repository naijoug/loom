# cc-haha

[NanmiCoder/cc-haha](https://github.com/NanmiCoder/cc-haha) @ [`da8fac8`](https://github.com/NanmiCoder/cc-haha/tree/da8fac8f36d1174343f177bdd45a9189cbd45ca4)（2026-12-10）· 15.8k ★ · TypeScript（Bun、Ink TUI、Electron + React 桌面端、手机端）· cc-haha Community Source License 1.0（禁止商用，不是开源许可证）

> **初查记录（2026-12-10）**　按固定提交通过 GitHub API 读取 README、`docs/internals/structure.md` 和文件树，没有阅读实现代码。

## 来源说明

`src/` 是一个完整的终端 Agent（`bin/claude-haha`、Ink REPL、`src/tools`、`src/commands`）。工具目录与 Claude Code 的内部工具名一一对应（AgentTool、BashTool、FileEditTool、ExitPlanModeTool、EnterWorktreeTool 等）。README 没有说明这部分代码从哪里来，来源和许可都存疑。**本笔记只记录产品形态，不阅读也不借用它的代码。**

## 定位

中文社区的「桌面端 Claude Code 工作台」：多会话、Worktree、Diff 审阅、图形化审批、多模型供应商、Agent Teams、Workflow 编排、手机端与 IM 远程控制。

## 功能全景与技术架构

**Electron 工作台 → 本机服务与模型循环 → 工具及工作区 → 手机与消息渠道**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 开始工作 | 首次选择模型与工作目录，普通会话和分支工作树适合不同隔离需求。在一个窗口切换任务，历史搜索用于找回旧请求，右侧工作区呈现实际文件结果。 | [sessions](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/docs/desktop/sessions.md) · [workspace](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/docs/desktop/workspace.md) |
| 执行与追踪 | 消息中检查读写、命令及子任务，工作区对照逐文件变化并支持回合撤销。模型请求追踪用于区分模型本身失败、工具失败和 UI 没显示完整结果。 | [sessions](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/docs/desktop/sessions.md) · [agent-framework](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/docs/internals/agent-framework.md) |
| 扩展与记忆 | 通过技能组织重复做法，MCP 管理外部服务。AutoDream 文档描述后台回看近期会话并整合旧记忆。记忆更新与当前模型上下文长度是两项独立设置。 | [agent-framework](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/docs/internals/agent-framework.md) · [autodream](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/docs/internals/autodream.md) |
| 定时运行 | 从对话提出时间要求或直接在侧栏管理。可续原会话或每次新开，聊天卡片与任务列表对应同一计划。查看结果时要追溯到具体执行。 | [schedule](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/docs/desktop/schedule.md) |
| 跨设备 | 手机 App 和浏览器扫码后可查看状态、追加消息。消息平台由各自适配器连接。电脑端负责实际执行，远程会话仍依赖桌面服务。 | [remote](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/docs/desktop/remote.md) |

### 运行路径与状态归属

桌面主进程管理服务生命周期。查询循环处理模型与工具，项目目录下的 JSONL 记录消息链。调度器构造运行选项并提取结果，桌面面板管理 MCP 连接和浏览器实例，IM 渠道与聊天核心分离。

**源码入口**　[桌面服务](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/desktop/electron/services/serverRuntime.ts) · [查询循环](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/src/query.ts) · [会话日志](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/src/utils/sessionStorage.ts) · [计划调度](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/src/server/services/cronScheduler.ts) · [MCP面板](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/src/services/mcp/MCPConnectionManager.tsx) · [IPC通道](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/desktop/electron/ipc/channels.ts) · [浏览器实例](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/desktop/src/lib/workspace/browserGuests.ts)

## 离开隔离目录时保留什么

Agent 可以在工具调用中进入工作树。离开时 keep 保留目录和分支，remove 请求同时删除两者。仅凭“任务结束”无法判断用户是否已经接收成果。

退出工具的输入定义额外的 `discard_changes` 确认。未提交文件和未合并提交都会触发保护，因此工作区没有未提交变化也可能仍有要保留的成果。

**Loom 验收建议**　关闭界面、归档任务、释放目录分别提供动作。构造已提交但主分支尚未合并的任务，清理对话框应显示待保留提交。

文档与实现　[README.md](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/README.md) · [EnterWorktreeTool.ts](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/src/tools/EnterWorktreeTool/EnterWorktreeTool.ts) · [ExitWorktreeTool.ts L33](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/src/tools/ExitWorktreeTool/ExitWorktreeTool.ts#L33) · [sessionStorage.ts L207](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/src/utils/sessionStorage.ts#L207)

[检索该产品的文档](../sources.html#a10) · [官方入口](https://cchaha.ai) · [官网原始索引](https://cchaha.ai/sitemap.xml) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Electron + React；Ink TUI；手机端 |
| U2 后台 | Bun 本机服务 |
| U3 与本机 Agent 的通信 | 自身就是一个终端 Agent；Antigravity 经 ACP |
| U4 / U5 状态与审批 | 自身事件 |
| U6 客户端与后台 | HTTP + WebSocket |
| U7 存储 | 按项目目录和会话 ID 保存 JSONL |

### 实现细节

[docs/internals/structure.md](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/docs/internals/structure.md)

- CLI / TUI（`src/entrypoints/cli.tsx`、`main.tsx`、`screens/`）与本地服务（`src/server`：Bun.serve 提供 HTTP 和 WebSocket）。
- 桌面端（`desktop/`，Electron）、手机端（`mobile/`）、IM 适配器、Computer Use 原生辅助程序（`native/`，Windows / Linux 复用 Vercel agent-desktop）。

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | 部分 | — | — |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | **会话活动面板**：任务进度、后台任务、SubAgent、来源 | 可借鉴 |
| B4 | 工具审批与权限档位 | ✓ 五档 | **五档权限模式**：从「询问」到「跳过」，危险命令、工具、AI 反问都在桌面端审批 | 部分已有（三档） |
| B5 | 多会话并行 | ✓ | **多会话工作台**：标签页、项目切换、终端入口、会话历史 | 已有 |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ✓ | **多模型供应商**：官方账号、第三方 API 预设、本地模型 | 不适用（Loom 调用各 Agent 自己的配置） |
| B8 | 内置终端 | ✓ | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A01 | **分支 / Worktree 启动**（A01 Worktree 隔离） | 新会话选择分支，决定当前工作树还是隔离 Worktree | A01：001、005、008、011、012、013、014、016、017、018 | 可借鉴 |
| A02、A08 | **逐文件 Diff，整轮撤销**（A02 Diff 审阅与行评论回送；A08 检查点与回退） | 右栏列出本轮改动，可整轮回滚 | A02：005、008、009、012、014、016、018；A08：001、007、018 | 可借鉴（需要检查点） |
| A15 | **模型请求追踪**（A15 错误归类与运行诊断） | 本地记录每轮请求的状态与耗时，定位卡死或失败的调用 | A15：002、012、019 | 可借鉴：运行诊断 |
| A18 | **全局搜索**（A18 全局搜索） | Cmd+K 全文搜索所有会话并跳到命中位置 | A18：015、017 | 可借鉴 |
| A24、A14 | **定时任务与用量统计**（A24 定时任务与事件自动化；A14 用量与额度） | 独立会话执行计划任务；本机 Token 趋势 | A24：001、002、003、004、008、009、011、012、013、014、015、018；A14：001、002、007、013、014、015、017、019 | 可借鉴（用量） |
| A25、A30 | **SubAgent、Agent Teams、Workflow**（A25 多 Agent 编排、团队、工作流；A30 自定义 Agent、预设） | 可视化创建子 Agent、团队泳道、模型编写的编排脚本 | A25：001、002、003、004、011、013、014、015；A30：007、016 | 不适用（当前） |
| A29 | **MCP 图形化管理、技能市场**（A29 MCP 与技能管理） | 三种传输、三种作用域；第三方技能 | A29：002、003、007、012、013 | 不适用 |
| A33、A34 | **手机 App、H5、IM**（A33 远程、Web、手机访问；A34 IM 渠道） | 扫码连接，审批、回答、派任务、停止 | A33：001、003、004、005、006、007、008、011、012、013、014、015、017；A34：003、015 | 不适用（当前） |
| A36 | **内置浏览器、图片生成、Computer Use、桌面宠物**（A36 内置浏览器与预览） |  | A36：003、004、005、008、011、012、013、015、018 | 不适用 |

## 值得参考的产品点

- **模型请求追踪**和**会话活动面板**：把「卡住了吗」这件事显式化。Loom 可以在运行详情中显示每回合的耗时与状态。
- **新会话时选择当前工作树或隔离 Worktree**，交给用户决定。

## 不宜照搬

- 代码来源存疑、许可证禁止商用：不要复制任何实现。
- 「跳过权限」档位与 IM 远程审批的安全边界太宽。
