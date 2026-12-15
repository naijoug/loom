# Warp

[warpdotdev/warp](https://github.com/warpdotdev/warp) @ [`e667852`](https://github.com/warpdotdev/warp/tree/e66785261e56db054a56bdc265eb51831ff1ef0e)（2026-12-10）· 66.3k ★ · Rust（自研 GPU UI 框架 warpui）· AGPL-3.0（UI 框架 crate 为 MIT）

> **初查记录（2026-12-10）**　仓库较大，没有完整下载；按固定提交通过 GitHub API 读取文件树和具体文件。

## 定位

「从终端长出来的 ADE」：自带编码 Agent，也可以托管第三方 CLI Agent（Claude Code、Codex、Gemini CLI、OpenCode 等）。客户端开源，仓库本身由 Warp Factories（云端 Agent 流水线）驱动开发，每个需求有 `specs/<ID>/PRODUCT.md` 和 `TECH.md`。

## 功能全景与技术架构

**终端块与代码视图 → Agent 驱动 → 本机或远程执行 → 会话及产物**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 日常终端 | 按窗口、标签和分屏组织工作。命令和输出组成可选中的块，既可查找和分享，也能作为 Agent 的上下文。SSH、子 shell 的增强能力取决于远端集成。 | [终端](https://docs.warp.dev/_llms-txt/terminal.txt) |
| 知识与复用 | Warp Drive 管理工作流、提示和 Notebook。项目规则、技能、代码库索引决定 Agent 能参考什么，MCP 添加外部工具。研究预览中的 Agent Memory 应单列，不能假设每个账号都启用。 | [全站手册](https://docs.warp.dev/llms-full.txt) · [Agent](https://docs.warp.dev/_llms-txt/agents.txt) |
| 委派与观察 | 原生 Agent 可先规划、拆成任务，再使用终端、浏览器或计算机工具。通过权限配置限制动作。外部 CLI 可以保留原生界面，由插件上报会话、活动和需要关注的状态。 | [Agent](https://docs.warp.dev/_llms-txt/agents.txt) |
| 评审和团队 | 在编辑器与评审面板查看和处理代码改动，附上截图或录屏用于验证。共享终端和分享 Agent 会话分别面向正在操作的终端和任务上下文。 | [代码](https://docs.warp.dev/_llms-txt/code.txt) · [全站手册](https://docs.warp.dev/llms-full.txt) |
| 无人值守 | 命令行入口适合脚本，自动化平台负责事件触发和远端运行。Factories 把调查、实现、评审和评估串成流水线，仓库说明将其列为需申请的服务。 | [自动化](https://docs.warp.dev/_llms-txt/automation-platform.txt) · [CLI](https://docs.warp.dev/_llms-txt/warp-agent-cli.txt) |

### 运行路径与状态归属

Rust 客户端把终端渲染、块列表、Agent 卡片与持久化分开。本地 SQLite 提供恢复资料，驱动协调检查点和运行时。终端插件以 OSC 上报事实，ACP 沙箱续接则要恢复 transcript 并协商协议。云平台调度内部实现不能从本机客户端推定。

**源码入口**　[终端块](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/ai/blocklist/block.rs) · [任务卡片](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/ai/agent_management/view.rs) · [运行驱动](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/ai/agent_sdk/driver.rs) · [检查点协同](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/ai/agent_sdk/driver/checkpoint_coordinator.rs) · [ACP续接](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/ai/agent_sdk/driver/harness/acp/resume.rs) · [Claude插件](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/terminal/cli_agent_sessions/plugin_manager/claude.rs) · [本地存储](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/persistence/sqlite.rs)

## 重新打开对话后，模型记得多少

在新沙箱继续旧对话时，界面可能已经有完整历史，CLI 还没有上次的上下文。Warp 先把保存的记录写回 CLI 预期的位置，再按初始化返回的能力选择重开方式。

支持 `session/resume` 时优先恢复。只有 `session/load` 时，Agent 会回放历史，界面已经恢复过的部分要丢弃。没有记录、能力不支持或请求被拒时可以开新会话。已有记录下载或写回失败则中止本次运行。源码还注明 Claude ACP 批准计划后的重启可能截断上传。

**Loom 验收建议**　分别模拟“只有历史”“已恢复 Agent”“记录损坏”。第一种要提示模型不会自动记得上文，第二种只出现一份历史，第三种要保留重试入口。

文档与实现　[README.md](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/README.md) · [resume.rs L9](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/ai/agent_sdk/driver/harness/acp/resume.rs#L9) · [sqlite.rs L36](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/persistence/sqlite.rs#L36) · [harness_persistence.rs](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/ai/agent_sdk/driver/harness/harness_persistence.rs)

[检索该产品的文档](../sources.html#a02) · [官方入口](https://docs.warp.dev) · [官网原始索引](https://docs.warp.dev/llms.txt) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Rust 自研 GPU UI |
| U2 后台 | 终端进程本身 |
| U3 与本机 Agent 的通信 | 自带 Agent；第三方 CLI 在终端里以原生界面运行；云端编排时读取 CLI 的会话记录 |
| U4 / U5 状态与审批 | 给各 CLI 安装插件，插件经 OSC 777 发出带版本的 JSON 事件 |
| U6 客户端与后台 | 进程内 |
| U7 存储 | 本机 SQLite，另有沙箱会话记录 |

相关功能：

- **结构化 OSC 协议**（U4）：带版本、环境变量协商、字段丰富。对 Loom：可借鉴：对照扩展 OSC 7501 字段。

### 实现细节

- `app/src`：terminal（blocks 模型、输入、CLI Agent 会话）、ai（`agent_sdk`、`blocklist`、`agent_management`、`orchestration`、`mcp`、`skills`）、workspace、settings_view。`crates/`：`warp_terminal`、`warpui`、`persistence`、`ai`、`warp_harness_usage`、`remote_server`、`computer_use` 等。
- **CLI Agent 结构化事件**：第三方 Agent 通过 OSC 777 发送标题为 `warp://cli-agent` 的通知，正文是带版本号的 JSON：agent、event、session_id、cwd、query / response、transcript_path、tool_name / tool_input、error_type，以及停止时仍在运行的后台任务数和定时唤醒数。环境变量 `WARP_CLI_AGENT_PROTOCOL_VERSION` 告诉 Agent 宿主支持的协议版本。[cli_agent_protocol.rs#L1-L40](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/crates/warp_core/src/cli_agent_protocol.rs#L1-L40)
- **事件来源**：为 Claude Code、Codex、Gemini、OpenCode 分别安装插件；Claude 用 `claude plugin marketplace add` + `claude plugin install`，并检查插件最低版本。[plugin_manager/claude.rs](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/terminal/cli_agent_sessions/plugin_manager/claude.rs)
- **Harness**：云端 / 编排运行 Claude Code 与 Codex 时，读取各自 transcript 用于恢复，把常见错误（额度用尽、套餐限额、无效 key、登录状态）归类显示。[harness/claude_code.rs](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/ai/agent_sdk/driver/harness/claude_code.rs)

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ 自带 + CLI | **第三方 CLI Agent 会话**：识别终端中运行的 Agent，显示状态、提问、工具使用；**内置 Agent 与执行配置**：自带 Agent、模型选择、执行权限配置（execution profiles） | 已有（OSC 7501）；不适用 |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | 部分（blocks） | — | — |
| B4 | 工具审批与权限档位 | 部分（自带 Agent） | — | — |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ✓ | — | — |
| B8 | 内置终端 | ✓ | **Blocks**：每条命令及其输出是一个可选中、可分享、可作为 Agent 上下文的块 | 可借鉴（终端页） |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A24 | **事件与计划任务** | 通过 [CLI schedule](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/crates/warp_cli/src/schedule.rs) 管理定时运行 | A24：001、003、004、008、009、010、011、012、013、014、015、018 | 参考 |
| A05 | **代码评审内容生成、块标题生成**（A05 AI 辅助评审） | AI 辅助 | A05：009、011、013、017 | 可借鉴（低优先级） |
| A14 | **用量统计**（A14 用量与额度） | `warp_harness_usage` 解析 Claude / Codex 用量 | A14：001、007、010、013、014、015、017、019 | 可借鉴 |
| A15 | **错误归类**（A15 错误归类与运行诊断） | 额度、限额、密钥、登录问题单独提示 | A15：010、012、019 | 可借鉴 |
| A16 | **后台任务提示**（A16 全局状态总览） | Agent 停止时报告仍在运行的后台任务与定时唤醒 | A16：004、011、012、013、018、019 | 可借鉴 |
| A16 | **Agent 管理视图**（A16 全局状态总览） | 集中查看本机与云端 Agent 会话 | A16：004、011、012、013、018、019 | 可借鉴 |
| A25 | **Warp Factories / 云 Agent**（A25 多 Agent 编排、团队、工作流） | 云端流水线与环境 | A25：001、003、004、010、011、013、014、015 | 不适用 |
| A29 | **MCP、skills、规则**（A29 MCP 与技能管理） | 统一管理 | A29：003、007、010、012、013 | 不适用（Loom 在 Chat 中禁用 MCP） |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 计算机操作、语音 | `computer_use`、voice | 不适用 |

## 值得参考的实现

- **OSC 协议设计**：唯一标识的标题、`v` 版本字段、宿主用环境变量宣告支持的版本，旧插件可以按版本降级。Loom 的 OSC 7501 可补充 `v` 字段、版本协商和后台任务数。
- **specs 目录**：每个需求一份产品文档和一份技术文档，与 Loom 的 `docs/plans/` 类似，可对照格式。

## 不宜照搬

- 通过 `claude plugin` 往用户的 Claude 配置安装插件；Loom 用 `--settings` 注入更干净。
- 自研 GPU UI 框架和云端功能。
