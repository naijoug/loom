# cc-haha

[NanmiCoder/cc-haha](https://github.com/NanmiCoder/cc-haha) @ [`da8fac8`](https://github.com/NanmiCoder/cc-haha/tree/da8fac8f36d1174343f177bdd45a9189cbd45ca4)（2026-12-10）· 15.8k ★ · TypeScript（Bun、Ink TUI、Electron + React 桌面端、手机端）· cc-haha Community Source License 1.0（禁止商用，不是开源许可证）

> 按固定提交通过 GitHub API 读取 README、`docs/internals/structure.md` 和文件树，没有阅读实现代码。

## 来源说明

`src/` 是一个完整的终端 Agent（`bin/claude-haha`、Ink REPL、`src/tools`、`src/commands`）。工具目录与 Claude Code 的内部工具名一一对应（AgentTool、BashTool、FileEditTool、ExitPlanModeTool、EnterWorktreeTool 等）。README 没有说明这部分代码从哪里来，来源和许可都存疑。**本笔记只记录产品形态，不阅读也不借用它的代码。**

## 定位

中文社区的「桌面端 Claude Code 工作台」：多会话、Worktree、Diff 审阅、图形化审批、多模型供应商、Agent Teams、Workflow 编排、手机端与 IM 远程控制。

## 架构

[docs/internals/structure.md](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/docs/internals/structure.md)

- CLI / TUI（`src/entrypoints/cli.tsx`、`main.tsx`、`screens/`）与本地服务（`src/server`：Bun.serve 提供 HTTP 和 WebSocket）。
- 桌面端（`desktop/`，Electron）、手机端（`mobile/`）、IM 适配器、Computer Use 原生辅助程序（`native/`，Windows / Linux 复用 Vercel agent-desktop）。

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 多会话工作台 | 标签页、项目切换、终端入口、会话历史 | 已有 |
| 全局搜索 | Cmd+K 全文搜索所有会话并跳到命中位置 | 可借鉴 |
| 分支 / Worktree 启动 | 新会话选择分支，决定当前工作树还是隔离 Worktree | 可借鉴 |
| 逐文件 Diff，整轮撤销 | 右栏列出本轮改动，可整轮回滚 | 可借鉴（需要检查点） |
| 五档权限模式 | 从「询问」到「跳过」，危险命令、工具、AI 反问都在桌面端审批 | 部分已有（三档） |
| 会话活动面板 | 任务进度、后台任务、SubAgent、来源 | 可借鉴 |
| 模型请求追踪 | 本地记录每轮请求的状态与耗时，定位卡死或失败的调用 | 可借鉴：运行诊断 |
| 定时任务与用量统计 | 独立会话执行计划任务；本机 Token 趋势 | 可借鉴（用量） |
| SubAgent、Agent Teams、Workflow | 可视化创建子 Agent、团队泳道、模型编写的编排脚本 | 不适用（当前） |
| 多模型供应商 | 官方账号、第三方 API 预设、本地模型 | 不适用（Loom 调用各 Agent 自己的配置） |
| MCP 图形化管理、技能市场 | 三种传输、三种作用域；第三方技能 | 不适用 |
| 内置浏览器、图片生成、Computer Use、桌面宠物 | | 不适用 |
| 手机 App、H5、IM | 扫码连接，审批、回答、派任务、停止 | 不适用（当前） |

## 值得参考的产品点

- **模型请求追踪**和**会话活动面板**：把「卡住了吗」这件事显式化。Loom 可以在运行详情中显示每回合的耗时与状态。
- **新会话时选择当前工作树或隔离 Worktree**，交给用户决定。

## 不宜照搬

- 代码来源存疑、许可证禁止商用：不要复制任何实现。
- 「跳过权限」档位与 IM 远程审批的安全边界太宽。
