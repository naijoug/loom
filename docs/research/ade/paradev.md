# Paradev（原 Superset）

[ParadevAI/Paradev](https://github.com/ParadevAI/Paradev) @ [`1ec7b86`](https://github.com/ParadevAI/Paradev/tree/1ec7b86c304bb783b136dcc67abd91ca970f46a0)（2026-12-10）· 17.3k ★ · Electron + React + Bun monorepo · MIT（云、移动端、自动化为付费计划）

> 原仓库 `superset-sh/superset` 已迁至此处，CLI 的 `superset` 名称仍保留为别名。本次下载的 tarball 不完整，`packages/` 未展开；结论来自 README、`AGENTS.md` 和 `apps/desktop/src/main`。

## 定位

「终端优先」的并行 Agent 工作台：每个任务一个 worktree、分支和终端，Agent 在终端里运行（也可作为聊天）。主打并行、diff 评审与 PR 合并、内置浏览器、自动化和云端工作区，以及可让 Agent 驱动 App 本身的 CLI、SDK 与 MCP 服务。

## 架构

- **进程**：Electron 主进程之外还有 `host-service`（监督进程）和 `pty-daemon`（持有 PTY）。daemon 升级时由旧进程启动新进程，通过 stdio 继承把 PTY master fd 交给后继者（`--handoff --snapshot=…`），终端不中断。[pty-daemon/index.ts#L1-L25](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/apps/desktop/src/main/pty-daemon/index.ts#L1-L25)
- **Agent 状态**：本机 HTTP hook 服务接收各 Agent 的生命周期事件，归一化后广播；侧栏显示工作中，完成时提示音，需要关注时 Dock 角标。[notifications/server.ts](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/apps/desktop/src/main/lib/notifications/server.ts)
- **自托管编排**：仓库要求开发 Agent 用 `paradev ws create --agent claude --prompt …`、`paradev terminals read` 等命令开 worktree 和子 Agent，而不是手写 git worktree。[AGENTS.md#L115-L140](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/AGENTS.md#L115-L140)

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 并行 worktree 工作区 | 每任务独立 worktree + 分支 + 终端；明确说明 worktree 不隔离进程 | 可借鉴 |
| Agent 状态与提醒 | 侧栏指示、完成提示音、Dock 角标、托盘 | 部分已有（终端标签状态）；提醒可借鉴 |
| Diff 查看器 | 查看、评论、直接编辑；选中 diff 行发给 Agent | 可借鉴 |
| PR 检查与合并 | 应用内看检查状态、合并 | 可借鉴（低优先级） |
| 内置浏览器 | 自动发现工作区端口；Design 模式点选元素交给 Agent；Agent 可操作页面 | 不适用于当前范围 |
| 自动化 | 定时或事件触发（评审请求、Slack、Linear、Sentry、webhook），每次运行开一个工作区 | 可借鉴（低优先级） |
| 云端工作区 | 每个工作区一台云机器 | 不适用 |
| 移动端 | iOS / Android 跟进、看 diff、合并 | 不适用（当前） |
| CLI / SDK / MCP | 外部程序与 Agent 可创建工作区、启动 Agent、读终端 | 部分已有（`loom` CLI）；读终端输出可借鉴 |
| 终端脚本 | 项目定义的 setup / run 脚本 | 可借鉴 |
| 插件 | 扩展面板与命令 | 不适用（当前） |
| 多 Agent | Claude Code、Codex、OpenCode、Gemini、Cursor Agent 等任意 CLI | 已有（检测 + 启用开关） |

## 值得参考的实现

- **PTY fd 交接**：loomd 托管终端，升级 daemon 时会中断终端；Paradev 的交接方式是无中断升级的参考。
- **「worktree 不是沙箱」的提示**：在 UI 里明说冲突与进程隔离的限制。
- **把 App 能力暴露为 CLI 并供 Agent 使用**，与 Loom 的 CLI 优先策略一致；`terminals read` 让一个 Agent 读取另一个 Agent 的终端。

## 不宜照搬

- 本机 hook 服务开放 `Access-Control-Allow-Origin: *` 的 HTTP 端口；Loom 应继续用用户私有 Unix socket。
- 依赖云账号的功能（远程访问、自动化、移动端）。
