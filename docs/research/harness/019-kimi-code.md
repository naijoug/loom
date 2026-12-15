# Kimi Code CLI

[MoonshotAI/kimi-code](https://github.com/MoonshotAI/kimi-code) @ [`b2bed32`](https://github.com/MoonshotAI/kimi-code/tree/b2bed32848cd82257ab4142b8225a7ef4f5985e9)（2026-12-10）· 8.4k ★ · TypeScript · MIT

> **初查记录（2026-12-10）**　读取 README 与 `docs/en/`。旧的 Python 版 [MoonshotAI/kimi-cli](https://github.com/MoonshotAI/kimi-cli)（11.4k ★）已归档，由本仓库接替。

## 定位

月之暗面的终端编码 Agent，单二进制，强调 TUI 启动快、视频输入和插件市场。[README.md](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/README.md)

## 功能全景与技术架构

**CLI、Web、远控或 ACP → 主会话及子 Agent → 工作树、任务和审批 → 事件文件**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 会话与偏好 | 可恢复、导出或分叉会话。长期参数保存在 TOML，工作目录对应独立会话分组。压缩改变后续模型输入，历史与元数据仍能用于查看。 | [sessions](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/docs/en/guides/sessions.md) · [config-files](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/docs/en/configuration/config-files.md) |
| 并行开发 | 普通工作树用来隔离检出。实验性 Tower 把大任务拆成 mission，worker 各自在独立分支工作，另由只读评审者复查，协调者决定是否合并。 | [tower](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/docs/en/guides/tower.md) · [worktrees](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/docs/en/guides/worktrees.md) |
| 权限 | Tower 只有协调者支持按需询问，worker 与 reviewer 自动运行。主界面的询问偏好不能直接当成每个执行者都逐条等用户确认。 | [tower](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/docs/en/guides/tower.md) |
| 远控 | `kimi rc` 生成连接入口，另一设备使用同一账号登录，查看进度、答复或继续。需要符合条件的付费账号，本机在线且不休眠，实际执行仍在本机。 | [remote-control](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/docs/en/guides/remote-control.md) |
| 宿主和扩展 | 编辑器可用 kimi acp，插件可分发技能等能力。宿主应区分内部审批事件和外部协议明确提供的通知，避免依赖未公开的字段。 | [kimi-acp](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/docs/en/reference/kimi-acp.md) · [plugins](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/docs/en/customization/plugins.md) |

### 运行路径与状态归属

会话索引按工作目录关联 session，`state.json` 记录会话状态，主 Agent 和每个子 Agent 各有 `wire.jsonl`。核心循环、压缩保留规则与工具审批各自处理事件，Tower 单独维护仓库协作状态，远程入口只改变控制位置。

**源码入口**　[审批事件](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/packages/agent-core-v2/src/agent/toolApproval/toolApprovalService.ts) · [压缩保留](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/packages/agent-core-v2/src/agent/contextMemory/compactionRetention.ts) · [回合循环](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/packages/agent-core-v2/src/agent/loop/loop.ts) · [ACP注册](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/apps/kimi-code/src/cli/sub/acp.ts) · [可视化会话](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/apps/vis/server/src/lib/session-store.ts) · [子任务事件](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/apps/kimi-code/src/tui/controllers/subagent-event-handler.ts) · [Tower存储](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/packages/agent-core-v2/src/features/tower/protocol/store.ts)

## 审批历史里为什么要保留取消和错误

用户可以从任务入口观察子任务。并行工作时，审批卡需要标出发起者，工具名本身不足以决定该把答复发回谁。

Agent Core V2 暴露审批请求和处理完成两个事件。载荷保留 Agent、回合、工具调用 ID、动作、展示信息及原始输入。结果区分通过、拒绝、取消、错误，并可附带会话范围、反馈和选项文本。内部事件未必逐字段出现在 ACP。

**Loom 验收建议**　两个子任务使用相同工具时取消其中一个。回放后另一张卡仍可答复，取消有独立状态，传输错误可以重试而不会被记成用户拒绝。

文档与实现　[slash-commands.md L35](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/docs/en/reference/slash-commands.md#L35) · [toolApprovalService.ts L41](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/packages/agent-core-v2/src/agent/toolApproval/toolApprovalService.ts#L41) · [toolApproval.ts](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/packages/agent-core-v2/src/agent/toolApproval/toolApproval.ts)

[检索该产品的文档](../sources.html#h19) · [官方入口](https://moonshotai.github.io/kimi-code/en) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | 单二进制，无需 Node；Windows 依赖 Git Bash |
| HU2 核心架构 | CLI + TUI；`kimi web` 本机 Web 界面（默认只绑定 127.0.0.1，有 DNS 重绑定检查） |
| HU3 模型层 | Kimi Code OAuth 或 Moonshot 开放平台 key |
| HU4 工具执行与隔离 | 三档权限；未见 OS 沙箱 |
| HU5 会话存储 | 按工作目录组织，state.json 保存状态，主 Agent 和各子 Agent 独立写 wire.jsonl |
| HU6 前端形态 | TUI、Web、IDE（经 ACP） |
| HU7 对外接入 | **`kimi -p … --output-format stream-json`**（参数名与 Claude Code 相同）；`kimi acp`。[kimi-command.md](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/docs/en/reference/kimi-command.md) |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1–HB3 | 文件、Shell、检索 | ✓ | 另有 shell 模式 |
| HB4 | 权限与审批档位 | ✓ | 三档：默认逐项问 / `--yolo`（Ask When Needed：常规编辑与命令自动，风险操作、提问、计划仍问）/ `--auto`（Never Ask，只有 Plan 模式的计划等待评审） |
| HB5 | 会话续接与历史 | ✓ | `-S`、`-c`；可分叉、导出 |
| HB6 | 上下文压缩 | ✓ | — |
| HB7 | 多模型 | 部分 | 以 Kimi 为主，模型别名 |
| HB8 | 项目指令文件 | ？ | — |
| HB9 | 非交互模式 | ✓ | print 模式，定义了退出码 |
| HB10 | MCP 客户端 | ✓ | `/mcp-config` 对话式添加、编辑、认证 |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA31、HA33、HA34 | **Tower（实验）** | 主 Agent 变为塔台，把任务拆成 mission；每个 mission 一个分支和 worktree，worker 并行开发并提交；构建类 mission 另派独立评审；提供合并检查与清理命令 | 可借鉴 |
| HA01 | 子 Agent | 内置 `coder`、`explore`、`plan`，隔离上下文 | — |
| HA02 | 计划模式 | `--plan` | — |
| HA33 | Worktree | `-w [name]`、`--worktree-base <ref>` | 可借鉴 |
| HA19 | 自定义 Agent | `--agent`、`--agent-file`（Markdown） | — |
| HA15 | **导入其他 Agent 的会话** | 从 Claude Code、Codex 导入会话 | 可借鉴 |
| HA05 | 视频输入 | 拖入录屏或视频 | — |
| HA16、HA17、HA20 | Hooks、技能、插件市场 | 安装时显示信任级别 | — |
| HA41 | 远程 | remote control、remote environment | 不适用（当前） |
| — | 提示预测（Beta） | 预测下一条输入 | — |

## 值得参考的实现

- **与 Claude Code 相同的 print 参数**：Loom 已有 Claude stream-json 适配器，可评估能否小改后复用于 Kimi（事件格式需另行核对）。
- **权限档位按「什么情况下仍要问」定义**，比按工具类型定义更容易向用户解释。

## 不宜照搬

- `--auto` 下除计划外全部自动执行且无 OS 沙箱。
