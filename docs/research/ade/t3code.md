# T3 Code

[pingdotgg/t3code](https://github.com/pingdotgg/t3code) @ [`6a21e50`](https://github.com/pingdotgg/t3code/tree/6a21e503f1a9edd6758e1501f03cec0b69299cef)（2026-12-10）· 95.5k ★ · TypeScript（Effect、React；Electron 桌面、Expo / Nitro 移动端）· MIT

> 仓库较大，没有完整下载；按固定提交通过 GitHub API 读取文件树和 `docs/user/` 文档。

## 定位

「编码 Agent 的开源控制面」：一个本机服务驱动用户已登录的 Agent（Claude Code、Codex、OpenCode、Grok Build、Antigravity、Kiro、Pi、任意 ACP Agent），桌面、Web、手机共用同一组线程。重视性能，掉帧视为 bug。[README.md](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/README.md)

## 架构

- `apps/server`：最大的模块是 `orchestration-v2`（约 600 个文件），其余有 `persistence`、`provider`、`mcp`、`vcs`、`pullRequest`、`scheduledTasks`、`usage`、`terminal`、`policy`。`packages/contracts` 定义协议，`packages/provider-*` 为各 Agent 适配。
- `t3 service install` 把服务装成用户级后台服务，默认只绑定 localhost；`t3 up --lan` 后才监听局域网 / Tailscale。配对码不写入日志。[background-service.md](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/background-service.md)

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 四档权限 | Supervised / Auto-accept edits / Auto（交给 provider 的自动审核）/ Full access；按线程设置，项目可覆盖，管理策略可设上限；文档列出各 provider 的差异与回退 | 已有三档；「只自动接受编辑」一档和差异表可借鉴 |
| 推送 hook 确认 | 低于 Full access 时，内置 PR 工具推送若会执行本地 git hook，每次都要确认，不提供「总是允许」 | 可借鉴 |
| 子 Agent 审批上浮 | 子 Agent 的审批请求显示在父对话中，标出子 Agent 名称 | 可借鉴 |
| 排队与引导 | 工作中发送可选 Queue（服务端保存到下一回合）或 Steer（注入当前回合）；排队消息可立即发送、编辑、删除 | 可借鉴 |
| 编辑早先的提示 | 只回退对话，或连同文件回退到该消息前的检查点（仅限 worktree 且无共享目录时） | 可借鉴 |
| 跨 provider 交接 | 中途换 provider 或 fork 时按预算转移历史：保留原始请求和最近回合，不截断新提示，省略部分可由 Agent 用工具读取 | 可借鉴，规则清晰 |
| 多账号实例 | 同一 Agent 用不同 `CLAUDE_CONFIG_DIR` 建多个实例 | 可借鉴 |
| 压缩策略 | Claude 自动压缩阈值、空闲线程压缩 | 不适用（交给 CLI） |
| 活动日志 | 工具调用摘要可展开；显示模式：全部、隐藏成功、全部隐藏、Zen（只看提示和最终回复）；审批、提问、错误始终显示 | 已有（工具活动）；显示模式可借鉴 |
| 大段粘贴转附件 | 超过 32 KiB 的粘贴变为文本附件 | 可借鉴 |
| 引用回复 | 选中助手回复文本，附注后作为引用发送 | 可借鉴 |
| Git 与 PR | 每个线程可用 worktree；一键提交、推送、开 PR；`#` 引用 PR | 可借鉴 |
| 多仓库项目 | 一个项目包含多个仓库 | 可借鉴（低优先级） |
| 外部 Agent 经 MCP 接入 | Claude Code / Codex / ChatGPT 通过 MCP 读线程、启动并发消息、看事件；首次连接需批准，有只读等权限级别 | 可借鉴：Loom 的 CLI 已覆盖一部分 |
| 远程与移动端 | 局域网、Tailscale、T3 Connect；iOS / Android；离线排队 | 不适用（当前） |
| 定时任务、用量、语音、HTML 渲染 | 配套功能 | 用量可借鉴 |

## 值得参考的实现

- **权限模式与 provider 差异写成表**，并说明不支持时回退到哪一档。[permission-modes.md](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/permission-modes.md)
- **交接历史预算**：默认 16000 token，可配置范围，估算规则保守。[portable-handoffs.md](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/portable-handoffs.md)
- **Queue / Steer 双动作**：默认动作和快捷键切换，Loom 加入回合中消息时可直接采用。[composer.md](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/docs/user/composer.md)

## 不宜照搬

- 新线程默认 Full access；Loom 应保持更保守的默认档。
- 云连接、移动端、外部 OAuth MCP 访问超出 Loom 当前的本机范围。
