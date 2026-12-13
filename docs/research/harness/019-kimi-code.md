# Kimi Code CLI

[MoonshotAI/kimi-code](https://github.com/MoonshotAI/kimi-code) @ [`b2bed32`](https://github.com/MoonshotAI/kimi-code/tree/b2bed32848cd82257ab4142b8225a7ef4f5985e9)（2026-12-10）· 8.4k ★ · TypeScript · MIT

> **初查记录（2026-12-10）**　读取 README 与 `docs/en/`。旧的 Python 版 [MoonshotAI/kimi-cli](https://github.com/MoonshotAI/kimi-cli)（11.4k ★）已归档，由本仓库接替。

## 定位

月之暗面的终端编码 Agent，单二进制，强调 TUI 启动快、视频输入和插件市场。[README.md](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/README.md)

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
| HU5 会话存储 | 本机会话（可导出、可导入） |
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
