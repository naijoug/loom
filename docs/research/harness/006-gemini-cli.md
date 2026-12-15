# Gemini CLI

[google-gemini/gemini-cli](https://github.com/google-gemini/gemini-cli) @ [`81ea1a3`](https://github.com/google-gemini/gemini-cli/tree/81ea1a3773fed80923b76216932029b870e5c81b)（2026-12-10）· 109.9k ★ · TypeScript · Apache-2.0

> **初查记录（2026-12-10）**　读取 README 与 `docs/` 的文件列表和部分文档。

## 定位

Google 的终端编码 Agent。**2026-06-18 起免费个人用户和 Google AI Pro / Ultra 已迁到 Antigravity CLI（`agy`）**；本仓库现只面向 Gemini Code Assist 企业版与 Code Assist for GitHub，README 说明它未针对 Gemini 4 调优、不宜用于跑分。[README.md](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/README.md)

## 功能全景与技术架构

**CLI 或 ACP 宿主 → GeminiClient → 调度与策略 → 工具、记录和恢复**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 启动和组织配置 | 面向企业使用的发行版本需要核实组织登录和管理员约束。用户设置、工作区设置和受管策略共同决定可用能力。`GEMINI.md` 文件层级补充项目约定。 | [enterprise](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/docs/cli/enterprise.md) · [gemini-md](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/docs/cli/gemini-md.md) |
| 添加能力 | 可用命令、技能、Hooks 和 MCP 提供不同粒度的复用。远端工具需要建立连接并协商鉴权，具体调用由调度器纳入策略判断。 | [acp-mode](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/docs/cli/acp-mode.md) · [enterprise](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/docs/cli/enterprise.md) |
| 隔离与审批 | 执行时区分策略能否通过、是否询问和选择哪种隔离环境。沙箱需要平台支持，受管设置还可能禁止用户自行调整。 | [sandbox](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/docs/cli/sandbox.md) · [enterprise](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/docs/cli/enterprise.md) |
| 检查点 | 启用 checkpointing 后可在工具修改前保存状态，使用 restore 选择具体检查点。rewind 以对话步骤为入口，可分别恢复聊天和代码，两种交互不要混为一个按钮。 | [checkpointing](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/docs/cli/checkpointing.md) · [rewind](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/docs/cli/rewind.md) |
| 外部调用 | 非交互任务可使用命令行输出。编辑器通过 ACP 维护长期连接、会话和操作确认。宿主必须保留调用和结果的对应关系。 | [acp-mode](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/docs/cli/acp-mode.md) |

### 运行路径与状态归属

CLI 配置组装客户端与模型资源，核心 Scheduler 管工具队列，PolicyEngine 负责决策。ChatRecordingService 保存对话记录，MCP 客户端负责外部服务，ACP Session 负责与编辑器交互。不同入口共享模型能力，但对话恢复和文件恢复各有依赖。

**源码入口**　[模型客户端](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/packages/core/src/core/client.ts) · [调用调度](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/packages/core/src/scheduler/scheduler.ts) · [对话记录](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/packages/core/src/services/chatRecordingService.ts) · [策略匹配](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/packages/core/src/policy/policy-engine.ts) · [配置](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/packages/core/src/config/config.ts) · [MCP客户端](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/packages/core/src/tools/mcp-client.ts) · [ACP会话](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/packages/cli/src/acp/acpSession.ts)

## 只撤销文件，或只重写对话

用户在回合选择器查看原始提示和受影响文件数，可同时恢复对话与文件、仅回退对话或仅恢复代码。保留失败讨论而移除失败修改，有助于继续让模型分析原因。

界面钩子负责交互，文件工具模块分开计算回合统计、目标范围影响和实际恢复。评估时应区分交互式 rewind 与另一份 checkpointing 文档所述机制，不能默认两者有相同覆盖范围。

**Loom 验收建议**　给每种恢复方式预览将保留的内容。用同一路径跨两轮修改、只有文字的回合和回合后手改文件测试影响统计及冲突提示。

文档与实现　[rewind.md L23](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/docs/cli/rewind.md#L23) · [rewindFileOps.ts L125](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/packages/cli/src/ui/utils/rewindFileOps.ts#L125) · [useRewind.ts](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/packages/cli/src/ui/hooks/useRewind.ts)

[检索该产品的文档](../sources.html#h06) · [官方入口](https://geminicli.com/docs) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | TypeScript；npm、Homebrew、MacPorts；每周 preview / stable，每日 nightly |
| HU2 核心架构 | CLI + core 包 |
| HU3 模型层 | Gemini（Code Assist、Vertex、付费 API key）；本机模型路由（Gemma） |
| HU4 工具执行与隔离 | 沙箱（macOS Seatbelt、容器）；受信任文件夹；策略引擎 |
| HU5 会话存储 | ChatRecordingService 以 JSONL 写入会话，旧 JSON 路径转换为新格式。[会话写入](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/packages/core/src/services/chatRecordingService.ts#L748) |
| HU6 前端形态 | TUI；IDE companion |
| HU7 对外接入 | headless（`--output-format json` / `stream-json`）；ACP 模式 |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1–HB3 | 文件、Shell、检索 | ✓ | `tools/file-system.md`、`shell.md` |
| HB4 | 权限与审批档位 | ✓ | 策略引擎 + 审批模式 |
| HB5 | 会话续接与历史 | ✓ | session management |
| HB6 | 上下文压缩 | ✓ | 另有 token caching |
| HB7 | 多模型 | 部分 | 只限 Gemini 系列 |
| HB8 | 项目指令文件 | ✓ | `GEMINI.md`，`.geminiignore` |
| HB9 | 非交互模式 | ✓ | headless |
| HB10 | MCP 客户端 | ✓ | 含 MCP resources |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA01 | 子 Agent、远程子 Agent | `core/subagents.md`、`core/remote-agents.md` | — |
| HA02、HA03 | 计划模式、待办 | `cli/plan-mode.md`、`tools/todos.md`、`tools/tracker.md` | — |
| HA10 | 模型引导 | `cli/model-steering.md` | 可借鉴 |
| HA11 | 检查点与回退 | `cli/checkpointing.md`、`cli/rewind.md` | 可借鉴 |
| HA14 | 记忆 | memory 工具 + auto memory | 不适用 |
| HA16、HA17、HA18、HA20 | Hooks、技能、自定义命令、扩展 | 各有一组文档；扩展可打包发布 | — |
| HA21 | 策略引擎 | `reference/policy-engine.md` | 可借鉴 |
| HA22、HA24 | 沙箱、受信任文件夹 | `cli/sandbox.md`、`cli/trusted-folders.md` | 可借鉴 |
| HA27 | ACP | `cli/acp-mode.md` | 可经通用 ACP 接入 |
| HA33 | Git worktree | `cli/git-worktrees.md` | — |
| HA40 | 模型路由 | `cli/model-routing.md` | — |
| HA42 | IDE 集成 | IDE companion 协议规格 | — |
| HA39 | 遥测 | `cli/telemetry.md` | — |

## 值得参考的实现

- **IDE companion 规格**写成独立文档，宿主与 CLI 的约定清楚。
- 文档按「工具一页」组织，便于对照每个工具的权限。

## 不宜照搬

- 个人用户已迁走，作为 Loom 新接入对象优先级低；需要 Google 模型时应看 Antigravity CLI（闭源）。
