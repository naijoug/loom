# Loom

Loom 是一个 macOS 原生 Agent 工作台。SwiftUI 桌面与 `loom` 命令行使用同一个 Swift 核心和本地 SQLite 资料库。Chat 按项目保存对话，支持流式输出、工具活动、停止和跨入口续聊。Research 只读运行，保存各轮报告，校验源码引用并支持查看对应行。

## 构建和打开

需要 macOS、Xcode，以及至少一个已经配置模型来源的本机 Codex、Claude Code 或 OpenCode。部署目标为 macOS 14，实测平台见实施记录。仓库已包含 Xcode 工程。修改 `project.yml` 时才需用 XcodeGen 重新生成。

```sh
swift build --product loom
scripts/debug.sh stop
scripts/debug.sh desktop
# 结束本次预览
scripts/debug.sh stop
```

预览脚本通过 Launch Services 启动 App，默认将预览资料保存在 `.build/desktop/preview-data/`，可用 `LOOM_DATA_DIR` 显式覆盖。

在 Xcode 中可打开 `LoomDesktop.xcodeproj` 运行 Loom scheme。也可执行 `scripts/debug.sh build`，从 Finder 打开 `.build/desktop/Build/Products/Debug/Loom.app`。该目录下的 `loom` 是同一次构建的命令行工具。

## 配置本机 Agent

打开侧栏底部的 **Agent 设置…**，或按 **⌘,**。Loom 自动检测 Codex、Claude Code 和 OpenCode；打开或关闭相应开关即刻生效。找不到非标准安装时，可用「选择程序…」浏览文件。默认使用各 CLI 已有的模型配置，菜单中可按需测试连接或为新会话指定模型。

Chat 与 Research 只列出已启用且找到可执行文件的 Agent。停用后可以继续阅读历史，重新启用后可发送。桌面与终端共享设置；排查启动问题时可用 `loom agent list` 查看实际解析结果。

OpenCode 使用 2.x 独立服务和本机已有的模型来源。本机模型清单可在设置中搜索，模型 ID 采用 `provider/model`。CLI 检测通过代表可执行文件及调用协议正常，实际模型访问权限以使用的账户和模型为准。Research 每回合检查 OpenCode 的有效权限，仅开放读取和搜索。Chat 允许编辑须逐回合授权。

Loom 先显示已找到的程序，再后台读取当前 macOS 账户的登录 shell 环境。点「重新检测」可补查仅在交互配置中加载的工具。默认启动会隔离宿主终端临时注入的账号和网关；shell 超时或输出无效时，设置页会提示已使用备用环境。需要有意使用当前终端导出的 provider 时，单次 CLI 命令可加 `--terminal-env`。

在 Agent 行尾菜单选「测试连接」，分别查看协议和认证状态。自定义网关、OpenCode 等通常需要真实回合才能判断模型访问权限。选择「测试模型…」并确认后，会在独立空目录中发出一次只读请求，使用相应账号的额度。终端对应入口如下。

```sh
loom agent doctor claude --json
loom agent doctor claude --test-model --json
loom agent doctor claude --terminal-env --test-model --json
```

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

桌面与 CLI 可交替使用同一个会话，同时写入会返回 busy。Ctrl-C 停止前台运行。进程退出或通信中断时保留已写入的回答；下一次发送可以回放有预算的历史。以相同的 `--request-id` 重试 `research new` 时，CLI 复用研究 ID 和首轮执行，同时检查项目、Agent、模型和问题是否一致。用 `--timeout-seconds` 设定时间上限。运行状态的退出码为成功 0、执行失败 1、用法错误 2、Agent 断连或运行已中断 3、超时 124、用户停止 130。

### 会话复用与审批

同一个桌面进程中的 Codex、Claude Code 会复用兼容的运行进程。空闲五分钟后回收；切换权限、程序、工作目录或模型来源时重新建立运行时。另一宿主推进过会话时，当前宿主重新打开数据库中的最新上下文。独立启动的 CLI 仍可使用持久化历史续聊。OpenCode 每回合使用独立进程。可从 `loom chat logs ID` 查看运行进程的 opened / reused 记录，`agent doctor --json` 提供各适配器的 sessionLifecycle 和 toolApproval 能力。

可写 Chat 需要先授权回合。Codex 或 Claude 随后向 Loom 请求审批时，桌面会显示命令或编辑参数、目标和本轮允许／拒绝按钮；本次批准只回答当前请求。Codex 的 sandbox 内常规操作按其自身策略执行。前台终端使用 `loom chat send ID --allow-write --question TEXT` 可回答 y 或 n；JSON 模式、重定向输入、只读 Research 和缺少可审核内容的请求直接拒绝。OpenCode 保留回合授权与自身受限工具集。审批记录保存决策、投递阶段及请求标识，正文和完整工具参数只在当前宿主展示。投递结果未知时不会自动重复授权。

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
- `LOOM_CODEX_PATH`、`LOOM_CLAUDE_PATH`、`LOOM_OPENCODE_PATH` 可指定可执行文件绝对路径。doctor 输出发现来源、环境来源、协议、认证及模型访问状态。
- Codex 每次验证项目沙箱，并关闭 hooks、插件、apps 和配置的 MCP。Claude 使用受限工具集合，Research 仅启用 Read/Glob/Grep。Claude 受限模式跳过用户 settings；若所选可信环境没有定义连接信息，Loom 从用户 settings 的 env 中筛选 Anthropic 模型和连接变量，仅传给本次 Claude 子进程。诊断记录执行模式、工具类型和终态，省略原始 stderr 与凭据。
- `swift test` 检查资料库、恢复和源码边界。`python3 scripts/smoke.py "$(swift build --show-bin-path)/loom"` 使用测试协议进程验证停止、进程树回收、跨进程续聊、研究与引用。
- `xcodebuild -project LoomDesktop.xcodeproj -scheme Loom -destination 'platform=macOS' -parallel-testing-enabled NO test` 验证原生窗口。可选真实桌面用例读取 `TEST_RUNNER_LOOM_UI_ACCEPTANCE_DATA`、`TEST_RUNNER_LOOM_UI_ACCEPTANCE_CHAT`、`TEST_RUNNER_LOOM_UI_ACCEPTANCE_RESEARCH`，分别指定下面真实测试创建的数据目录、Codex 会话与研究 ID。
- `python3 scripts/acceptance.py "$(swift build --show-bin-path)/loom" codex` 在临时项目上执行真实模型回合，会消耗账户额度。可替换成 `claude` 或 `opencode`。使用 `LOOM_TEST_CODEX_MODEL`、`LOOM_TEST_CLAUDE_MODEL` 或 `LOOM_TEST_OPENCODE_MODEL` 指定对应的测试模型。

[实施方案与验收记录](docs/plans/2026-12-02/04:58-swift-native-chat-research.md)

P0 的三种 CLI 启动场景可用 `python3 scripts/p0-matrix.py <loom>` 复跑；Launch Services 桌面场景使用 `python3 scripts/p0-desktop-matrix.py <loom> <Loom.app>`。两项都会请求真实模型。两回环服务的认证隔离测试为 `python3 scripts/p0-provider-check.py <loom>`。详见[运行时阶段记录](docs/plans/2026-12-02/18:39-swift-agent-runtime.md)。

P1 离线验收使用 `python3 scripts/p1-acceptance.py "$(swift build --show-bin-path)/loom"`。添加 `--live codex` 或 `--live claude` 会运行同宿主三轮真实模型问答及前台审批，消耗模型额度。测试只允许预先核对的临时项目操作。
