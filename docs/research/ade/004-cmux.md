# cmux

[manaflow-ai/cmux](https://github.com/manaflow-ai/cmux) @ [`046874b`](https://github.com/manaflow-ai/cmux/tree/046874b34187e9a1b50eb6f49de60ea2d9b85bc6)（2026-12-10）· 29.1k ★ · Swift + AppKit，渲染用 libghostty · GPL-3.0

> **初查记录（2026-12-10）**　本仓库较大，没有完整下载；按固定提交通过 GitHub API 读取文件树和具体文件。

## 定位

为并行运行 Agent 设计的原生 macOS 终端：竖向标签、分屏、通知、内置浏览器，以及可脚本化的 CLI 与 socket API。项目自称「原语而非方案」，不规定使用 Agent 的方式。与 Loom 终端页的方向最接近（原生 Swift、终端托管 Agent、状态上报）。

## 功能全景与技术架构

**窗口 → 工作区 → 分屏与 surface → 终端、网页或远程会话**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 组织工作 | 以侧栏组织工作区，分屏可以放终端和浏览器。目录、分支、端口和运行状态帮助定位任务。窗口布局和真正运行的终端程序需要分别恢复。 | [agent-messages](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/agent-messages.md) · [multi-machine-sessions](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/multi-machine-sessions.md) |
| 关注与操作 | 通知面板按来源定位，Feed 承接可阻塞的权限、计划和问题。声音、角标及转发根据事件和用户偏好决定，已读和完成审批是两个动作。 | [feed](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/feed.md) · [notifications](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/notifications.md) |
| Agent 协作 | 面板之间的消息有排队、送达和已读过程。等待人类答复时可延迟交付，消息还要注明来自另一 Agent。团队协作需要维持来源和目标 surface 的绑定。 | [agent-messages](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/agent-messages.md) |
| 自动化 | 命令行和本地 socket 让外部工具定位并操控面板。自动化规则订阅进程内事件，按工作区标签和面板类型过滤，设置触发频率，再依次执行动作。 | [automations](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/automations.md) |
| 远端与恢复 | 可把不同机器上的任务放到同一入口。恢复命令能从 Subrouter 索引选择中断的 Claude 会话，在新隔离工作区用有限上下文启动 Codex，属于交接，无法复原原进程。 | [agent-recovery](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/agent-recovery.md) · [multi-machine-sessions](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/multi-machine-sessions.md) |

### 运行路径与状态归属

Swift 管理工作区树和焦点，Ghostty 视图负责终端，浏览面板独立管理导航。TerminalController 处理 socket 命令，通知存储以工作区及具体面板定位事件，AutomationEngine 订阅事件总线。窗口关闭、进程退出、通知消失各有独立生命周期。

**源码入口**　[命令入口](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/Sources/TerminalController.swift) · [工作区状态](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/Sources/Workspace.swift) · [终端视图](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/Sources/GhosttyTerminalView.swift) · [浏览面板](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/Sources/Panels/BrowserPanel.swift) · [通知存储](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/Sources/TerminalNotificationStore.swift) · [自动化订阅](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/Sources/AutomationEngine.swift)

## 把通知带回需要处理的终端

用户可以在通知面板找到 Agent 的消息，也能从系统通知获知进展。处理权限、计划或提问使用 Feed 桥接。一次提示音和一次可回答的请求有不同的生命周期。

CLI 策略把完成、需要权限、空闲提醒、其他事件分别编码。权限和空闲可以共用需要输入的声音，元数据仍保留类别、待处理标记，还能附加 Agent、子任务与关联键，供接收端按偏好筛选。

**Loom 验收建议**　关闭完成提示音后触发审批，再从另一个窗口答复。原窗口应能撤掉待处理标记，避免用户点击已处理请求。

文档与实现　[notifications.md L3](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/notifications.md#L3) · [AgentHookNotificationPolicy.swift L10](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/CLI/AgentHookNotificationPolicy.swift#L10)

[检索该产品的文档](../sources.html#a04) · [官方入口](https://cmux.com/docs) · [官网原始索引](https://cmux.com/llms.txt) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Swift + AppKit，libghostty 渲染 |
| U2 后台 | App 自身 |
| U3 与本机 Agent 的通信 | CLI 在终端里以原生界面运行 |
| U4 / U5 状态与审批 | Claude hooks 经 `--settings` 注入，另有 20 种 Agent 的 hook 配置；环境变量绑定终端；支持的来源可在 Feed 或终端处理 |
| U6 客户端与后台 | App 的 CLI 与 socket API |
| U7 存储 | JSON 文件（hook 会话记录） |

相关功能：

- **多 Agent hooks**（U4）：`cmux hooks setup <agent>` 支持 Codex、OpenCode、Gemini、Cursor、Copilot、Kimi 等 20 种。对 Loom：部分已有（Claude 钩子、OSC 7501）。

### 实现细节

- **模块**：`Sources/`（App、Panels、Surfaces、Sidebar、Cloud、Mobile 等）+ `Packages/macOS|iOS|Shared` 下的大量 Swift 包，另有 `cmux-tui`（Rust）、`daemon/remote`、`web/`（云端）。读取用户现有的 `~/.config/ghostty/config`。
- **会话绑定**：每个终端 surface 启动时注入受保护的环境变量 `CMUX_SURFACE_ID`、`CMUX_WORKSPACE_ID`，手动输入的 `claude` / `codex` 也会继承。hook 触发时按环境变量、tty、pid 等多个信号找到所属 surface。[agent-session-tracking-spec.md](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/agent-session-tracking-spec.md)
- **Claude 集成**：包装命令用 `--settings` 传入 cmux 自己的 hooks，不改用户配置。非决策类 hook 进入 App 的有序队列，决策类 hook 同步直连；`StopFailure` 单独处理 API 错误导致的回合中断。[CMUXCLI+ClaudeHookSettings.swift](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/CLI/CMUXCLI+ClaudeHookSettings.swift)
- **hook 会话记录**：`~/.cmuxterm/<agent>-hook-sessions.json` 记录会话 ID、surface、cwd、pid、生命周期（running / idle / needsInput / unknown）和清理过的启动参数（保留模型、沙箱、cwd 相关参数，去掉提示词和凭据），用于恢复。[agent-hooks.md](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/agent-hooks.md)

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ 任意 CLI | — | — |
| B2 | 会话管理 | 部分（恢复） | **会话恢复**：按记录的启动参数和会话 ID 重新启动 | 可借鉴 |
| B3 | 结构化消息流 | ✗ 原生界面 | — | — |
| B4 | 工具审批与权限档位 | 部分（Feed 与终端） | [Feed](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/feed.md) 可接收权限、计划和问题，见 [socket 分派](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/Sources/TerminalController.swift#L1853) | 按来源呈现可选操作 |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | — | — | — |
| B8 | 内置终端 | ✓ | **分屏**：横竖分屏 | 可借鉴 |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A24 | **事件与计划任务** | 进程内事件触发通知、RPC、命令和 webhook，可限频 | A24：001、002、003、008、009、010、011、012、013、014、015、018 | 参考 |
| A13 | **通知环与通知面板**（A13 通知与注意力分级） | 需要关注时面板出现蓝色描边、标签点亮；面板集中列出待处理通知，跳到最近未读 | A13：005、006、008、011、012、013、019 | 可借鉴 |
| A13 | **通知分类**（A13 通知与注意力分级） | 按「需要输入 / 权限 / 等待 / 完成 / 错误」分别受设置控制；识别否定句（「没有失败」不算失败）；不编造「需要你关注」文案 | A13：005、006、008、011、012、013、019 | 可借鉴 |
| A16 | **竖向标签元数据**（A16 全局状态总览） | 显示 git 分支、关联 PR 状态、工作目录、监听端口、最新通知文本 | A16：002、011、012、013、018、019 | 可借鉴：Loom 终端标签 |
| A21 | **Agent 休眠**（A21 Agent 休眠与恢复） | 后台空闲且可恢复的 Agent 超过上限时结束进程，回到标签时用保存的会话恢复；有后台任务时不休眠 | A21：011 | 可借鉴（低优先级） |
| A25 | **Claude Teams**（A25 多 Agent 编排、团队、工作流） | `cmux claude-teams` 把队友模式的成员开成原生分屏 | A25：001、002、003、010、011、013、014、015 | 不适用（当前） |
| A26 | **Agent 间消息**（A26 Agent 间消息） | `cmux agent message` 发给另一个工作区的 Agent，排队 → 送达 → 已读；等待人工答复时暂缓；正文前加「这不是操作者的指令」提示；可按全局、Agent、工作区关闭 | A26：003、015 | 可借鉴，安全设计值得参考 |
| A28 | **CLI 与 socket API**（A28 把 App 能力开放给外部 Agent） | 创建工作区、分屏、发送按键、打开 URL | A28：001、005、008、009、011 | 部分已有（`loom terminal`） |
| A33 | **SSH 工作区**（A33 远程、Web、手机访问） | `cmux ssh` 远程工作区，浏览器流量走远端网络 | A33：001、003、005、006、007、008、010、011、012、013、014、015、017 | 不适用（当前） |
| A33 | **云端工作区、iOS App**（A33 远程、Web、手机访问） | 云 VM，手机查看 | A33：001、003、005、006、007、008、010、011、012、013、014、015、017 | 不适用 |
| A36 | **内置浏览器**（A36 内置浏览器与预览） | 可脚本化（移植 agent-browser）：可访问性树快照、点击、填表、执行 JS；可导入浏览器 cookie | A36：003、005、008、010、011、012、013、015、018 | 不适用于当前范围 |
| A37 | **自定义命令**（A37 项目脚本） | 项目 `cmux.json` 中的命令出现在命令面板 | A37：005、008、014 | 可借鉴 |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 工作区自动命名 | 回合结束时用 AI 给工作区和标签命名（可选） | 可借鉴 |

## 值得参考的实现

- **用 `--settings` 注入 hooks + 环境变量绑定**，与 Loom 的做法一致；cmux 补充了 tty/pid 兜底和决策类 hook 同步直连，可以对照完善 `loom hook`。
- **通知文本分类器**：[AgentHookNotificationPolicy.swift](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/CLI/AgentHookNotificationPolicy.swift)
- **Agent 间消息的边界**：纯文本、拒绝控制字符、32 KiB 上限、明确标注来源。[agent-messages.md](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/agent-messages.md)
- **恢复参数清理**：只保留能安全重放的参数。

## 不宜照搬

- `hooks setup` 会给部分 Agent 写入用户级配置；Loom 应优先用启动参数注入。
- 功能已扩展到云 VM、CI runner、移动端，规模远超 Loom 需要的部分。
