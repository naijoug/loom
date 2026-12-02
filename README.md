# Loom

Loom 是一个 macOS 原生 Agent 工作台。SwiftUI 桌面与 `loom` 命令行使用同一个 Swift 核心和本地 SQLite 资料库。Chat 按项目保存对话，支持流式输出、工具活动、停止和跨入口续聊。Research 只读运行，保存各轮报告，校验源码引用并支持查看对应行。

## 构建和打开

需要 macOS、Xcode，以及至少一个已经配置模型来源的本机 Codex 或 Claude Code。部署目标为 macOS 14，实测平台见实施记录。仓库已包含 Xcode 工程。修改 `project.yml` 时才需用 XcodeGen 重新生成。

```sh
swift build --product loom
scripts/debug.sh stop
scripts/debug.sh desktop
# 结束本次预览
scripts/debug.sh stop
```

在 Xcode 中可打开 `LoomDesktop.xcodeproj` 运行 Loom scheme。也可执行 `scripts/debug.sh build`，从 Finder 打开 `.build/desktop/Build/Products/Debug/Loom.app`。该目录下的 `loom` 是同一次构建的命令行工具。

## Chat

在桌面点文件夹按钮打开项目，选 Agent，输入消息并按 ⌘↩。允许修改项目时，发送前需要逐回合确认。命令行使用 `--allow-write` 显式授权单个 Chat 回合。

```sh
LOOM_BIN="$(swift build --show-bin-path)/loom"
"$LOOM_BIN" agent doctor
project_id=$("$LOOM_BIN" project add "$PWD")
chat_id=$("$LOOM_BIN" chat new --project "$project_id" --agent codex)
"$LOOM_BIN" chat send "$chat_id" --question "这个项目的入口在哪里？"
"$LOOM_BIN" chat show "$chat_id"
"$LOOM_BIN" chat logs "$chat_id"
```

桌面与 CLI 可交替使用同一个会话，同时写入会返回 busy。Ctrl-C 停止前台运行。进程退出或通信中断时保留已写入的回答；下一次发送可以回放有预算的历史。CLI 可用 `--request-id` 去重，`--timeout-seconds` 设定时间上限。运行状态的退出码为成功 0、失败或中断恢复 1、用法错误 2、超时 124、用户停止 130。

## Research

```sh
"$LOOM_BIN" research new --project "$project_id" --agent codex --question "配置的覆盖顺序是什么？给出源码行。"
"$LOOM_BIN" research list
"$LOOM_BIN" research ask <研究ID> --question "哪个调用点使用了这个结果？"
"$LOOM_BIN" research sources <研究ID>
"$LOOM_BIN" research source <研究ID> --turn <回合ID> --index 1
```

无项目时运行于 Loom 管理的独立工作目录。Research 支持指定模型、读取历史和重试最近一次未完成的问题。项目引用显示为可点击的文件和行号；打开时重新校验路径、范围和内容指纹。文件行能定位只说明引用有效，结论是否得到支持仍可对照原文判断。聊天或报告在系统浏览器打开 HTTP(S) 链接。

## 运行环境与验证

- 默认数据目录为 `~/Library/Application Support/Loom Native/`。`LOOM_DATA_DIR` 可指定测试目录。旧版源码和架构保存在 tag `archive/pre-swift-rewrite-2026-12-02`。
- `LOOM_CODEX_PATH`、`LOOM_CLAUDE_PATH` 可指定可执行文件绝对路径。doctor 验证协议握手；模型网关和账号需用真实回合验证。
- Codex 每次验证项目沙箱，并关闭 hooks、插件、apps 和配置的 MCP。Claude 使用受限工具集合，Research 仅启用 Read/Glob/Grep。Claude 受限模式跳过用户 settings；若当前环境没有定义连接信息，Loom 从用户 settings 的 env 中筛选 Anthropic 模型和连接变量，仅传给本次 Claude 子进程。诊断记录执行模式、工具类型和终态，省略原始 stderr 与凭据。
- `swift test` 检查资料库、恢复和源码边界。`python3 scripts/smoke.py "$(swift build --show-bin-path)/loom"` 使用测试协议进程验证停止、进程树回收、跨进程续聊、研究与引用。
- `xcodebuild -project LoomDesktop.xcodeproj -scheme Loom -destination 'platform=macOS' -parallel-testing-enabled NO test` 验证原生窗口。可选真实桌面用例读取 `TEST_RUNNER_LOOM_UI_ACCEPTANCE_DATA`、`TEST_RUNNER_LOOM_UI_ACCEPTANCE_CHAT`、`TEST_RUNNER_LOOM_UI_ACCEPTANCE_RESEARCH`，分别指定下面真实测试创建的数据目录、Codex 会话与研究 ID。
- `python3 scripts/acceptance.py "$(swift build --show-bin-path)/loom" codex` 在临时项目上执行真实模型回合，会消耗账户额度。可替换成 `claude`，或用 `LOOM_TEST_CODEX_MODEL`、`LOOM_TEST_CLAUDE_MODEL` 指定测试模型。

[实施方案与验收记录](docs/plans/2026-12-02/04:58-swift-native-chat-research.md)
