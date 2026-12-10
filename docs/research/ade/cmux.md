# cmux

[manaflow-ai/cmux](https://github.com/manaflow-ai/cmux) @ [`046874b`](https://github.com/manaflow-ai/cmux/tree/046874b34187e9a1b50eb6f49de60ea2d9b85bc6)（2026-12-10）· 29.1k ★ · Swift + AppKit，渲染用 libghostty · GPL-3.0

> 本仓库较大，没有完整下载；按固定提交通过 GitHub API 读取文件树和具体文件。

## 定位

为并行运行 Agent 设计的原生 macOS 终端：竖向标签、分屏、通知、内置浏览器，以及可脚本化的 CLI 与 socket API。项目自称「原语而非方案」，不规定使用 Agent 的方式。与 Loom 终端页的方向最接近（原生 Swift、终端托管 Agent、状态上报）。

## 架构

- **模块**：`Sources/`（App、Panels、Surfaces、Sidebar、Cloud、Mobile 等）+ `Packages/macOS|iOS|Shared` 下的大量 Swift 包，另有 `cmux-tui`（Rust）、`daemon/remote`、`web/`（云端）。读取用户现有的 `~/.config/ghostty/config`。
- **会话绑定**：每个终端 surface 启动时注入受保护的环境变量 `CMUX_SURFACE_ID`、`CMUX_WORKSPACE_ID`，手动输入的 `claude` / `codex` 也会继承。hook 触发时按环境变量、tty、pid 等多个信号找到所属 surface。[agent-session-tracking-spec.md](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/agent-session-tracking-spec.md)
- **Claude 集成**：包装命令用 `--settings` 传入 cmux 自己的 hooks，不改用户配置。非决策类 hook 进入 App 的有序队列，决策类 hook 同步直连；`StopFailure` 单独处理 API 错误导致的回合中断。[CMUXCLI+ClaudeHookSettings.swift](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/CLI/CMUXCLI+ClaudeHookSettings.swift)
- **hook 会话记录**：`~/.cmuxterm/<agent>-hook-sessions.json` 记录会话 ID、surface、cwd、pid、生命周期（running / idle / needsInput / unknown）和清理过的启动参数（保留模型、沙箱、cwd 相关参数，去掉提示词和凭据），用于恢复。[agent-hooks.md](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/agent-hooks.md)

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 通知环与通知面板 | 需要关注时面板出现蓝色描边、标签点亮；面板集中列出待处理通知，跳到最近未读 | 可借鉴 |
| 通知分类 | 按「需要输入 / 权限 / 等待 / 完成 / 错误」分别受设置控制；识别否定句（「没有失败」不算失败）；不编造「需要你关注」文案 | 可借鉴 |
| 竖向标签元数据 | 显示 git 分支、关联 PR 状态、工作目录、监听端口、最新通知文本 | 可借鉴：Loom 终端标签 |
| 分屏 | 横竖分屏 | 可借鉴 |
| 多 Agent hooks | `cmux hooks setup <agent>` 支持 Codex、OpenCode、Gemini、Cursor、Copilot、Kimi 等 20 种 | 部分已有（Claude 钩子、OSC 7501） |
| Agent 间消息 | `cmux agent message` 发给另一个工作区的 Agent，排队 → 送达 → 已读；等待人工答复时暂缓；正文前加「这不是操作者的指令」提示；可按全局、Agent、工作区关闭 | 可借鉴，安全设计值得参考 |
| Agent 休眠 | 后台空闲且可恢复的 Agent 超过上限时结束进程，回到标签时用保存的会话恢复；有后台任务时不休眠 | 可借鉴（低优先级） |
| 会话恢复 | 按记录的启动参数和会话 ID 重新启动 | 可借鉴 |
| 工作区自动命名 | 回合结束时用 AI 给工作区和标签命名（可选） | 可借鉴 |
| Claude Teams | `cmux claude-teams` 把队友模式的成员开成原生分屏 | 不适用（当前） |
| 内置浏览器 | 可脚本化（移植 agent-browser）：可访问性树快照、点击、填表、执行 JS；可导入浏览器 cookie | 不适用于当前范围 |
| SSH 工作区 | `cmux ssh` 远程工作区，浏览器流量走远端网络 | 不适用（当前） |
| CLI 与 socket API | 创建工作区、分屏、发送按键、打开 URL | 部分已有（`loom terminal`） |
| 自定义命令 | 项目 `cmux.json` 中的命令出现在命令面板 | 可借鉴 |
| 云端工作区、iOS App | 云 VM，手机查看 | 不适用 |

## 值得参考的实现

- **用 `--settings` 注入 hooks + 环境变量绑定**，与 Loom 的做法一致；cmux 补充了 tty/pid 兜底和决策类 hook 同步直连，可以对照完善 `loom hook`。
- **通知文本分类器**：[AgentHookNotificationPolicy.swift](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/CLI/AgentHookNotificationPolicy.swift)
- **Agent 间消息的边界**：纯文本、拒绝控制字符、32 KiB 上限、明确标注来源。[agent-messages.md](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/agent-messages.md)
- **恢复参数清理**：只保留能安全重放的参数。

## 不宜照搬

- `hooks setup` 会给部分 Agent 写入用户级配置；Loom 应优先用启动参数注入。
- 功能已扩展到云 VM、CI runner、移动端，规模远超 Loom 需要的部分。
