# T3 Code

[pingdotgg/t3code](https://github.com/pingdotgg/t3code) @ [`6a21e50`](https://github.com/pingdotgg/t3code/tree/6a21e503f1a9edd6758e1501f03cec0b69299cef)（2026-12-10）· 95.5k ★ · TypeScript（Effect、React；Electron 桌面、Expo / Nitro 移动端）· MIT

> **初查记录（2026-12-10）**　仓库较大，没有完整下载；按固定提交通过 GitHub API 读取文件树和 `docs/user/` 文档。

## 定位

「编码 Agent 的开源控制面」：一个本机服务驱动用户已登录的 Agent（Claude Code、Codex、OpenCode、Grok Build、Antigravity、Kiro、Pi、任意 ACP Agent），桌面、Web、手机共用同一组线程。重视性能，掉帧视为 bug。[README.md](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/README.md)

## 功能全景与技术架构

**客户端连接环境 → 服务端编排 → Provider 与工作目录 → 事件投影**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 项目和环境 | 一个客户端可以连多台服务器。浏览器与设备保存外观和确认偏好，服务器保存运行默认值。项目覆盖优先，其次是环境、仓库 `t3.json` 和内置默认。“全部环境”只批量改在线目标。 | [project-settings](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/project-settings.md) |
| 开工与移交 | 在项目里选仓库、分支、工作树及 Provider 实例。输入区可以放文件、引用 PR、调用技能。切换 Provider 时按预算移交对话，旧版迁移会保留消息和线程属性，运行中的进程、审批和检查点不会一起迁入。 | [thread-migration](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/thread-migration.md) · [portable-handoffs](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/portable-handoffs.md) |
| 执行与协作 | 主线程聚合子任务、提问和审批。Labs 访客链接只共享一个线程，需要在线的 T3 Connect 主机，限一个浏览器、24 小时。访客消息先成为请求，由主人决定是否按现有权限执行。 | [guest-links](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/guest-links.md) · [subagents](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/subagents.md) |
| 检查与交付 | 内置浏览器与终端共用工作环境。活动日志用于观察调用，回合结束后还要生成检查点、差异和 PR 状态。模型停止计时后，后处理仍可继续。 | [architecture](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/internals/01_architecture.md) · [browser](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/browser.md) |
| 周期任务 | 单次提示可交给定时任务或 webhook。Labs 工作流用 TypeScript 连接多个 Agent、代码步骤和人工问题。完成的步骤有检查点，停用功能时既有运行暂停，重新启用后继续。 | [workflows](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/workflows.md) |

### 运行路径与状态归属

客户端运行库管理连接与订阅，RPC 按方法核权限。Orchestrator 串行决策，EventSink 把事件、投影、命令回执和待执行动作一起写入 SQLite。提交后 EffectWorker 调用外部进程，结果重新变成命令。有界事件窗口不足以重建全部历史，恢复依赖持久投影。

**源码入口**　[命令决策](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/apps/server/src/orchestration-v2/Orchestrator.ts) · [事务写入](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/apps/server/src/orchestration-v2/EventSink.ts) · [提交后执行](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/apps/server/src/orchestration-v2/EffectWorker.ts) · [工作流引擎](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/apps/server/src/workflows/WorkflowEngine.ts) · [终端托管](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/apps/server/src/terminal/Manager.ts) · [RPC授权](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/apps/server/src/auth/RpcAuthorization.ts) · [Claude适配](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/apps/server/src/provider/ClaudeProvider.ts)

## 排队时还能调整什么

正在修测试时，用户可以把“先解释这个失败”送入当前回合，也能把“接着补文档”留给下一回合。前者依赖 Agent 的引导能力。编辑最近一条和立即发出最早一条使用不同快捷键，斜杠命令会等到回合结束。

服务用 SQLite 保存投影，迁移为带 `queued_turn` 意图的消息建立索引。调度时先按消息 ID 找到对应运行，再区分委派完成、唤醒通知与普通消息。每组内部按位置排序，再比较各组队首请求时间。用户调整普通消息顺序时不会移动自动回报。

**Loom 验收建议**　让用户连发两条再交换顺序，同时让子任务结束。队列应显示改后的顺序、单独显示子任务回报，重连后能区分已接收与已执行。

文档与实现　[composer.md L42](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/composer.md#L42) · [QueuedRunOrder.ts L8](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/apps/server/src/orchestration-v2/QueuedRunOrder.ts#L8) · [092_QueuedTurnInputIndexJsonValid.ts L6](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/apps/server/src/persistence/Migrations/092_QueuedTurnInputIndexJsonValid.ts#L6) · [Sqlite.ts](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/apps/server/src/persistence/Sqlite.ts)

[检索该产品的文档](../sources.html#a01) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Electron、Web、Expo 手机端 |
| U2 后台 | Node（Effect）本机服务，可装为用户后台服务 |
| U3 与本机 Agent 的通信 | Claude：官方 Agent SDK；Codex：app-server；Cursor、OpenCode、Kiro、Pi 各有 provider；其他走 ACP |
| U4 / U5 状态与审批 | 协议事件；审批经服务转给各客户端 |
| U6 客户端与后台 | 本机服务的网络 API，默认只绑定 localhost |
| U7 存储 | 服务端 SQLite，运行投影与待发输入索引 |

### 实现细节

- `apps/server`：最大的模块是 `orchestration-v2`（约 600 个文件），其余有 `persistence`、`provider`、`mcp`、`vcs`、`pullRequest`、`scheduledTasks`、`usage`、`terminal`、`policy`。`packages/contracts` 定义协议，`packages/provider-*` 为各 Agent 适配。
- `t3 service install` 把服务装成用户级后台服务，默认只绑定 localhost；`t3 up --lan` 后才监听局域网 / Tailscale。配对码不写入日志。[background-service.md](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/background-service.md)

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ | — | — |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | **活动日志**：工具调用摘要可展开；显示模式：全部、隐藏成功、全部隐藏、Zen（只看提示和最终回复）；审批、提问、错误始终显示 | 已有（工具活动）；显示模式可借鉴 |
| B4 | 工具审批与权限档位 | ✓ 四档 | **四档权限**：Supervised / Auto-accept edits / Auto（交给 provider 的自动审核）/ Full access；按线程设置，项目可覆盖，管理策略可设上限；文档列出各 provider 的差异与回退（另见 A12）；**子 Agent 审批上浮**：子 Agent 的审批请求显示在父对话中，标出子 Agent 名称 | 已有三档；「只自动接受编辑」一档和差异表可借鉴；可借鉴 |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | **多仓库项目**：一个项目包含多个仓库 | 可借鉴（低优先级） |
| B7 | 模型选择 | ✓ | — | — |
| B8 | 内置终端 | ✓ | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A25 | **多阶段工作流** | Labs 脚本工作流，支持多阶段执行和检查点恢复 | A25：002、003、004、010、011、013、014、015 | 参考 |
| A03、A01 | **Git 与 PR**（A03 提交、推送与 PR；A01 Worktree 隔离） | 每个线程可用 worktree；一键提交、推送、开 PR；`#` 引用 PR | A03：005、008、011、012、013、016、017、018；A01：005、008、010、011、012、013、014、016、017、018 | 可借鉴 |
| A06 | **排队与引导**（A06 回合中排队 / 引导） | 工作中发送可选 Queue（服务端保存到下一回合）或 Steer（注入当前回合）；排队消息可立即发送、编辑、删除 | A06：005、008、012、018 | 可借鉴 |
| A07、A08 | **编辑早先的提示**（A07 分叉、编辑早先消息；A08 检查点与回退） | 只回退对话，或连同文件回退到该消息前的检查点（仅限 worktree 且无共享目录时） | A07：005、006、007、008、011、012、018；A08：007、010、018 | 可借鉴 |
| A07 | **跨 provider 交接**（A07 分叉、编辑早先消息） | 中途换 provider 或 fork 时按预算转移历史：保留原始请求和最近回合，不截断新提示，省略部分可由 Agent 用工具读取 | A07：005、006、007、008、011、012、018 | 可借鉴，规则清晰 |
| A11 | **推送 hook 确认**（A11 审批规则） | 低于 Full access 时，内置 PR 工具推送若会执行本地 git hook，每次都要确认，不提供「总是允许」 | A11：003、014、018 | 可借鉴 |
| A12 | **四档权限**（A12 模型自动审核档） | 见上方基础功能 B4 | A12：013 | 已有三档；「只自动接受编辑」一档和差异表可借鉴 |
| A35 | **访客协作** | Labs 限定单个线程，访客输入需主人同意 | A35：006、014 | 参考 |
| A24、A14 | **定时任务、用量、语音、HTML 渲染**（A24 定时任务与事件自动化；A14 用量与额度） | 配套功能 | A24：002、003、004、008、009、010、011、012、013、014、015、018；A14：002、007、010、013、014、015、017、019 | 用量可借鉴 |
| A28 | **外部 Agent 经 MCP 接入**（A28 把 App 能力开放给外部 Agent） | Claude Code / Codex / ChatGPT 通过 MCP 读线程、启动并发消息、看事件；首次连接需批准，有只读等权限级别 | A28：004、005、008、009、011 | 可借鉴：Loom 的 CLI 已覆盖一部分 |
| A31 | **多账号实例**（A31 并发配置隔离与多账号） | 同一 Agent 用不同 `CLAUDE_CONFIG_DIR` 建多个实例 | A31：015 | 可借鉴 |
| A33 | **远程与移动端**（A33 远程、Web、手机访问） | 局域网、Tailscale、T3 Connect；iOS / Android；离线排队 | A33：003、004、005、006、007、008、010、011、012、013、014、015、017 | 不适用（当前） |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 压缩策略 | Claude 自动压缩阈值、空闲线程压缩 | 不适用（交给 CLI） |
| 大段粘贴转附件 | 超过 32 KiB 的粘贴变为文本附件 | 可借鉴 |
| 引用回复 | 选中助手回复文本，附注后作为引用发送 | 可借鉴 |

## 值得参考的实现

- **权限模式与 provider 差异写成表**，并说明不支持时回退到哪一档。[permission-modes.md](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/permission-modes.md)
- **交接历史预算**：默认 16000 token，可配置范围，估算规则保守。[portable-handoffs.md](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/portable-handoffs.md)
- **Queue / Steer 双动作**：默认动作和快捷键切换，Loom 加入回合中消息时可直接采用。[composer.md](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/composer.md)

## 不宜照搬

- 新线程默认 Full access；Loom 应保持更保守的默认档。
- 云连接、移动端、外部 OAuth MCP 访问超出 Loom 当前的本机范围。
