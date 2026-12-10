# Warp

[warpdotdev/warp](https://github.com/warpdotdev/warp) @ [`e667852`](https://github.com/warpdotdev/warp/tree/e66785261e56db054a56bdc265eb51831ff1ef0e)（2026-12-10）· 66.3k ★ · Rust（自研 GPU UI 框架 warpui）· AGPL-3.0（UI 框架 crate 为 MIT）

> 仓库较大，没有完整下载；按固定提交通过 GitHub API 读取文件树和具体文件。

## 定位

「从终端长出来的 ADE」：自带编码 Agent，也可以托管第三方 CLI Agent（Claude Code、Codex、Gemini CLI、OpenCode 等）。客户端开源，仓库本身由 Warp Factories（云端 Agent 流水线）驱动开发，每个需求有 `specs/<ID>/PRODUCT.md` 和 `TECH.md`。

## 架构

- `app/src`：terminal（blocks 模型、输入、CLI Agent 会话）、ai（`agent_sdk`、`blocklist`、`agent_management`、`orchestration`、`mcp`、`skills`）、workspace、settings_view。`crates/`：`warp_terminal`、`warpui`、`persistence`、`ai`、`warp_harness_usage`、`remote_server`、`computer_use` 等。
- **CLI Agent 结构化事件**：第三方 Agent 通过 OSC 777 发送标题为 `warp://cli-agent` 的通知，正文是带版本号的 JSON：agent、event、session_id、cwd、query / response、transcript_path、tool_name / tool_input、error_type，以及停止时仍在运行的后台任务数和定时唤醒数。环境变量 `WARP_CLI_AGENT_PROTOCOL_VERSION` 告诉 Agent 宿主支持的协议版本。[cli_agent_protocol.rs#L1-L40](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/crates/warp_core/src/cli_agent_protocol.rs#L1-L40)
- **事件来源**：为 Claude Code、Codex、Gemini、OpenCode 分别安装插件；Claude 用 `claude plugin marketplace add` + `claude plugin install`，并检查插件最低版本。[plugin_manager/claude.rs](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/terminal/cli_agent_sessions/plugin_manager/claude.rs)
- **Harness**：云端 / 编排运行 Claude Code 与 Codex 时，读取各自 transcript 用于恢复，把常见错误（额度用尽、套餐限额、无效 key、登录状态）归类显示。[harness/claude_code.rs](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/ai/agent_sdk/driver/harness/claude_code.rs)

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| Blocks | 每条命令及其输出是一个可选中、可分享、可作为 Agent 上下文的块 | 可借鉴（终端页） |
| 第三方 CLI Agent 会话 | 识别终端中运行的 Agent，显示状态、提问、工具使用 | 已有（OSC 7501） |
| 结构化 OSC 协议 | 带版本、环境变量协商、字段丰富 | 可借鉴：对照扩展 OSC 7501 字段 |
| 后台任务提示 | Agent 停止时报告仍在运行的后台任务与定时唤醒 | 可借鉴 |
| 错误归类 | 额度、限额、密钥、登录问题单独提示 | 可借鉴 |
| Agent 管理视图 | 集中查看本机与云端 Agent 会话 | 可借鉴 |
| 内置 Agent 与执行配置 | 自带 Agent、模型选择、执行权限配置（execution profiles） | 不适用 |
| 用量统计 | `warp_harness_usage` 解析 Claude / Codex 用量 | 可借鉴 |
| MCP、skills、规则 | 统一管理 | 不适用（Loom 在 Chat 中禁用 MCP） |
| 代码评审内容生成、块标题生成 | AI 辅助 | 可借鉴（低优先级） |
| Warp Factories / 云 Agent | 云端流水线与环境 | 不适用 |
| 计算机操作、语音 | `computer_use`、voice | 不适用 |

## 值得参考的实现

- **OSC 协议设计**：唯一标识的标题、`v` 版本字段、宿主用环境变量宣告支持的版本，旧插件可以按版本降级。Loom 的 OSC 7501 可补充 `v` 字段、版本协商和后台任务数。
- **specs 目录**：每个需求一份产品文档和一份技术文档，与 Loom 的 `docs/plans/` 类似，可对照格式。

## 不宜照搬

- 通过 `claude plugin` 往用户的 Claude 配置安装插件；Loom 用 `--settings` 注入更干净。
- 自研 GPU UI 框架和云端功能。
