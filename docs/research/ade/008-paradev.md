# Paradev（原 Superset）

[ParadevAI/Paradev](https://github.com/ParadevAI/Paradev) @ [`1ec7b86`](https://github.com/ParadevAI/Paradev/tree/1ec7b86c304bb783b136dcc67abd91ca970f46a0)（2026-12-10）· 17.3k ★ · Electron + React + Bun monorepo · MIT（云、移动端、自动化为付费计划）

> **初查记录（2026-12-10）**　原仓库 `superset-sh/superset` 已迁至此处，CLI 的 `superset` 名称仍保留为别名。本次下载的 tarball 不完整，`packages/` 未展开；结论来自 README、`AGENTS.md` 和 `apps/desktop/src/main`。

## 定位

「终端优先」的并行 Agent 工作台：每个任务一个 worktree、分支和终端，Agent 在终端里运行（也可作为聊天）。主打并行、diff 评审与 PR 合并、内置浏览器、自动化和云端工作区，以及可让 Agent 驱动 App 本身的 CLI、SDK 与 MCP 服务。

## 接管已有工作树

用户可能早已用命令行建好了分支目录。桌面端可以接入已有工作树，目录失踪时也有独立的工作区缺失界面。这样，项目还在、某个工作目录不在的情况可以单独处理。

host-service 在要求独立目录的路径上先规范化比较仓库与工作树路径。接管过程接收已有工作区 ID，结果显式标出是否复用记录。前端因此可以区分首次纳管与回到已有工作区。

**Loom 验收建议**　同一路径从不同入口导入两次应回到同一工作区。目录被外部工具移动时保留会话和重新定位入口，避免直接重建空目录。

文档与实现　[README.md](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/README.md) · [require-independent-worktree.ts L6](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/packages/host-service/src/trpc/router/workspace-creation/shared/require-independent-worktree.ts#L6) · [adopt-existing-worktree.ts L44](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/packages/host-service/src/trpc/router/workspace-creation/shared/adopt-existing-worktree.ts#L44) · [db.ts L3](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/packages/host-service/src/db/db.ts#L3) · [WorkspaceMissingWorktreeState.tsx](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/apps/desktop/src/renderer/routes/_authenticated/_dashboard/workspace/%24workspaceId/components/WorkspaceMissingWorktreeState/WorkspaceMissingWorktreeState.tsx)

[检索该产品的文档](../sources.html#a08) · [官方入口](https://docs.paradev.com) · [官网原始索引](https://docs.paradev.com/llms.txt) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Electron + React |
| U2 后台 | host-service + pty-daemon |
| U3 与本机 Agent 的通信 | CLI 在 PTY 终端里以原生界面运行 |
| U4 / U5 状态与审批 | 本机 HTTP hook 服务接收生命周期事件；审批在终端里完成 |
| U6 客户端与后台 | Electron IPC |
| U7 存储 | host-service 使用 SQLite 与 Drizzle |

### 实现细节

- **进程**：Electron 主进程之外还有 `host-service`（监督进程）和 `pty-daemon`（持有 PTY）。daemon 升级时由旧进程启动新进程，通过 stdio 继承把 PTY master fd 交给后继者（`--handoff --snapshot=…`），终端不中断。[pty-daemon/index.ts#L1-L25](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/apps/desktop/src/main/pty-daemon/index.ts#L1-L25)
- **Agent 状态**：本机 HTTP hook 服务接收各 Agent 的生命周期事件，归一化后广播；侧栏显示工作中，完成时提示音，需要关注时 Dock 角标。[notifications/server.ts](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/apps/desktop/src/main/lib/notifications/server.ts)
- **自托管编排**：仓库要求开发 Agent 用 `paradev ws create --agent claude --prompt …`、`paradev terminals read` 等命令开 worktree 和子 Agent，而不是手写 git worktree。[AGENTS.md#L115-L140](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/AGENTS.md#L115-L140)

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ 任意 CLI | **多 Agent**：Claude Code、Codex、OpenCode、Gemini、Cursor Agent 等任意 CLI | 已有（检测 + 启用开关） |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | 部分 | — | — |
| B4 | 工具审批与权限档位 | 部分（终端内） | — | — |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ？ | — | — |
| B8 | 内置终端 | ✓ | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A01 | **并行 worktree 工作区**（A01 Worktree 隔离） | 每任务独立 worktree + 分支 + 终端；明确说明 worktree 不隔离进程 | A01：001、005、010、011、012、013、014、016、017、018 | 可借鉴 |
| A02 | **Diff 查看器**（A02 Diff 审阅与行评论回送） | 查看、评论、直接编辑；选中 diff 行发给 Agent | A02：005、009、010、012、014、016、018 | 可借鉴 |
| A03 | **PR 检查与合并**（A03 提交、推送与 PR） | 应用内看检查状态、合并 | A03：001、005、011、012、013、016、017、018 | 可借鉴（低优先级） |
| A13 | **Agent 状态与提醒**（A13 通知与注意力分级） | 侧栏指示、完成提示音、Dock 角标、托盘 | A13：004、005、006、011、012、013、019 | 已有（侧栏状态、系统通知、Dock 角标、菜单栏） |
| A20 | **升级不中断终端**（A20 后台升级或重启不中断） | pty-daemon 升级时把 PTY master fd 交给新进程，见「底层与通信」 | A20：011、018 | 可借鉴：loomd 升级会中断终端 |
| A24 | **自动化**（A24 定时任务与事件自动化） | 定时或事件触发（评审请求、Slack、Linear、Sentry、webhook），每次运行开一个工作区 | A24：001、003、010、012、013、014、015、018 | 可借鉴（低优先级） |
| A28 | **CLI / SDK / MCP**（A28 把 App 能力开放给外部 Agent） | 外部程序与 Agent 可创建工作区、启动 Agent、读终端 | A28：001、004、005、009、011 | 部分已有（`loom` CLI）；读终端输出可借鉴 |
| A32 | **插件**（A32 插件 / 扩展） | 扩展面板与命令 | A32：003、012、015、017 | 不适用（当前） |
| A33 | **云端工作区**（A33 远程、Web、手机访问） | 每个工作区一台云机器 | A33：001、003、004、005、006、007、010、011、012、013、014、015、017 | 不适用 |
| A33 | **移动端**（A33 远程、Web、手机访问） | iOS / Android 跟进、看 diff、合并 | A33：001、003、004、005、006、007、010、011、012、013、014、015、017 | 不适用（当前） |
| A36 | **内置浏览器**（A36 内置浏览器与预览） | 自动发现工作区端口；Design 模式点选元素交给 Agent；Agent 可操作页面 | A36：003、004、005、010、011、012、013、015、018 | 不适用于当前范围 |
| A37 | **终端脚本**（A37 项目脚本） | 项目定义的 setup / run 脚本 | A37：004、005、014 | 可借鉴 |

## 值得参考的实现

- **PTY fd 交接**：loomd 托管终端，升级 daemon 时会中断终端；Paradev 的交接方式是无中断升级的参考。
- **「worktree 不是沙箱」的提示**：在 UI 里明说冲突与进程隔离的限制。
- **把 App 能力暴露为 CLI 并供 Agent 使用**，与 Loom 的 CLI 优先策略一致；`terminals read` 让一个 Agent 读取另一个 Agent 的终端。

## 不宜照搬

- 本机 hook 服务开放 `Access-Control-Allow-Origin: *` 的 HTTP 端口；Loom 应继续用用户私有 Unix socket。
- 依赖云账号的功能（远程访问、自动化、移动端）。
