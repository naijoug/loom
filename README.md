# Loom

Loom 是一个 macOS 原生 Agent 工作台。SwiftUI 桌面与 `loom` 命令行通过本机 Unix socket 连接 Swift 后台服务 `loomd`。后台服务运行 Agent 并写入 SQLite。Chat 按项目保存对话，支持流式输出、工具活动、停止和跨入口续聊。Research 只读运行，保存各轮报告，校验源码引用并支持查看对应行。

桌面只有一个主窗口：侧栏切换 Chat、Research、Bot、终端与设置，可按 ⌃⌘S 收起；工具审批、写入确认、模型编辑和源码查看都在页面内展开，不另开弹窗。每个 Agent 有自己的图标和配色（Claude Code 橙色、Codex 蓝紫、OpenCode 石墨、ACP 青绿），会话和输入框随所用 Agent 换色。Research 左侧为报告，右侧为源码面板，点引用即在右侧显示校验后的源码行，中间分隔条可拖动调整比例。

## 项目结构

```
src/
├── Core/          共享引擎：LoomCore（存储、运行时、Agent 适配器、本机协议）与 LoomSystem（C 系统封装）
├── macOS/         Mac 专属：SwiftUI App、后台服务 loomd、命令行 loom、UI 测试、Xcode 工程
└── TestSupport/   假 Agent 程序与故障注入宿主，供测试和验收脚本使用
scripts/           预览与验收脚本
docs/              架构（architecture/）、实施计划（plans/）、调研（research/）
```

技术架构见 [docs/architecture](docs/architecture/README.md)，计划与验收记录见 [docs/plans](docs/plans/README.md)。以后加入的 iOS 端放在 `src/iOS/`，通过 `loomd` 与 Mac 通信，规划见 [iOS 端](docs/architecture/ios.md)。

## 构建和打开

需要 macOS、Xcode，以及至少一个已经配置模型来源的本机 Agent。内置适配器支持 Codex、Claude Code 和 OpenCode，也可注册 ACP v1 程序。部署目标为 macOS 14，实测平台见实施记录。仓库已包含 Xcode 工程 `src/macOS/LoomDesktop.xcodeproj`。修改 `src/macOS/project.yml` 后，在 `src/macOS/` 下运行 `xcodegen generate` 重新生成。

```sh
swift build
scripts/debug.sh stop
scripts/debug.sh desktop
# 结束本次预览
scripts/debug.sh stop
```

预览脚本通过 Launch Services 启动 App，默认将预览资料保存在 `.build/desktop/preview-data/`，可用 `LOOM_DATA_DIR` 显式覆盖。

在 Xcode 中可打开 `src/macOS/LoomDesktop.xcodeproj` 运行 Loom scheme。也可执行 `scripts/debug.sh build`，从 Finder 打开 `.build/desktop/Build/Products/Debug/Loom.app`。该目录下的 `loom` 是同一次构建的命令行工具。

## Loom Agent、Bot 与更新

- **Loom Agent** 是自带的 Agent，直接调用模型服务商。在「设置 → 模型服务商」添加 DeepSeek、OpenAI、Gemini、Anthropic、OpenRouter 或本机 Ollama 等服务商。Key 只保存在本机资料目录。
- **Bot** 是常驻助理，有自己的记忆和定时任务，可选 Loom Agent 或本机 Agent 作为引擎。命令行入口为 `loom bot`。
- **更新**：正式版每天检查一次，也可用菜单「Loom → 检查更新…」，安装前会询问。

## 配置本机 Agent

点侧栏底部的 **Agent 设置**，或按 **⌘,**，设置在主窗口内以页面打开。Loom 自动检测 Codex、Claude Code 和 OpenCode；打开或关闭相应开关即刻生效。找不到非标准安装时，可用「选择程序…」浏览文件。默认使用各 CLI 已有的模型配置，菜单中可按需测试连接或为新会话指定模型。

Chat 与 Research 只列出已启用且找到可执行文件的 Agent。停用后可以继续阅读历史，重新启用后可发送。桌面与终端共享设置；排查启动问题时可用 `loom agent list` 查看实际解析结果。

OpenCode 默认使用 ACP v1、2.x 独立服务和本机已有的模型来源。本机模型清单可在设置中搜索，模型 ID 采用 `provider/model`。CLI 检测通过代表可执行文件及调用协议正常，实际模型访问权限以使用的账户和模型为准。Research 每回合检查 OpenCode 的有效权限，仅开放读取和搜索。Chat 允许编辑须逐回合授权。

Loom 先显示已找到的程序，再后台读取当前 macOS 账户的登录 shell 环境。点「重新检测」可补查仅在交互配置中加载的工具。默认启动会隔离宿主终端临时注入的账号和网关；shell 超时或输出无效时，设置页会提示已使用备用环境。需要有意使用当前终端导出的 provider 时，单次 CLI 命令可加 `--terminal-env`。

在 Agent 行尾菜单选「测试连接」，分别查看协议和认证状态。自定义网关、OpenCode 等通常需要真实回合才能判断模型访问权限。选择「测试模型…」并确认后，会在独立空目录中发出一次只读请求，使用相应账号的额度。终端对应入口如下。

```sh
loom agent doctor claude --json
loom agent doctor claude --test-model --json
loom agent doctor claude --terminal-env --test-model --json
```

### 添加 ACP Agent

在「Agent 设置 → 添加 ACP Agent」打开的表单中选择本机已发现的程序，点「测试并添加」。已有 Copilot、Kimi 或 Vibe 等已知启动器时，Loom 会补好启动参数。自定义程序使用命令名及每行一个参数。注册只运行握手；模型是否能响应取决于该程序自己的登录或 provider 配置。默认模型菜单按需查询已公布的模型。

```sh
loom acp discover
loom acp register copilot
loom agent doctor acp.copilot --json
loom agent models acp.copilot --json
# 自定义 ACP 启动器
loom acp register my-agent --command my-agent --arguments '["acp","--stdio"]'
```

通用 ACP 启动器可在 Chat 中选择，支持「问我」与「全部授权」两档，CLI 对应 `--access ask|full`（`--allow-write` 等同 `ask`）。Loom 只转发 Agent 主动发起的一次性审批。尚未验证只读能力的启动器不会出现在 Research 的可选列表。

OpenCode 已验证只读 Research，并支持新旧协议切换。在设置页 OpenCode 的「执行协议」菜单选择，或运行 `loom agent backend opencode run`。运行 `loom agent backend opencode acp` 恢复默认。已有会话仍可打开。若仍连接着 P3 及更早的后台服务，请先结束活动任务，再退出旧服务并打开新版。

## Chat

⌘N 继承当前对话的项目。新建页草稿按项目和类型分别保留，现有会话各自保留草稿，退出应用后清空。上翻阅读暂停自动跟随，点「回到最新」或滚回底部可恢复。

最后一轮失败、取消、超时或中断时，可按当前权限重试，或点「编辑后发送」把原问题放回输入框。重试会新增一轮，原记录和草稿保留，之前对文件的修改也会保留。旧版后台没有 Chat 重试能力时只能取回原文。

新对话的输入框上方可选择项目（菜单中「打开项目文件夹…」登记新项目）、Agent 和模型，输入消息后按 ↩ 发送，⇧↩ 换行（可在「设置 → 通用」改为 ⌘↩ 发送）。输入框左下角的权限菜单决定 Agent 遇到需要审批的操作时由谁决定：「问我」（默认，逐项审批）、「自动审核」（Codex `approvalsReviewer: auto_review`，Claude Code `--permission-mode auto`；OpenCode 与通用 ACP 不提供）、「全部授权」（Codex `danger-full-access` + `never`，Claude Code `bypassPermissions`，OpenCode 放开编辑、shell 与联网工具，通用 ACP 由 Loom 自动允许其审批请求）。权限按会话独立保存，新对话默认「问我」。在新建页更换项目或 Agent 会重置权限。「全部授权」只对本次启动中的当前会话生效，重启后恢复为「问我」。命令行使用 `--access ask|auto|full`，`--allow-write` 等同 `--access ask`。

```sh
LOOM_BIN="$(swift build --show-bin-path)/loom"
"$LOOM_BIN" agent doctor
project_id=$("$LOOM_BIN" project add "$PWD")
chat_id=$("$LOOM_BIN" chat new --project "$project_id" --agent codex)
"$LOOM_BIN" chat send "$chat_id" --question "这个项目的入口在哪里？"
"$LOOM_BIN" chat show "$chat_id"
"$LOOM_BIN" chat logs "$chat_id"
```

终端里的回合和 `chat logs` 按「类型 + 目标」逐行列出工具，例如 `[run] swift test → failed (exit 1)`、`[read] src/App.swift`、`[web] 搜索词`。命令写不完整时只显示该组命令的用法，`loom chat --help` 也是如此。

Chat 按执行顺序显示正文和工具卡片。点击卡片查看或复制可用的命令、相对路径、退出码及构建或测试摘要。同一次调用的状态在原处更新。没有明确结果时显示「结果未知」或「未返回结果」。工具报告的局部改动统计只覆盖该次调用。复制回答仍只复制正文。

支持 `chatTimeline` 的后台默认先读取最近 8 轮 Chat，大回合可能缩小页长。向上滚动后可点「加载更早的消息」，顶部用量始终按整个会话计算。旧后台和只有短标签的旧回合保留原活动摘要。Research 的工具卡片集中在报告前，不拆开正文与源码引用。

已有 Chat 可在输入框左下角选择下一轮模型。选择后可撤销，发送或重试被后台受理时才更改这个会话。选择「默认」会读取当时的 Agent 默认设置，没有指定默认模型时由 Agent 决定。模型变更后用最近 8 轮以内的成功问答重建上下文，原记录和其他会话不变。模型不可用时，也可从最后一轮失败卡片选择模型再重试。此功能适用于 Codex、Claude Code 和 OpenCode，需后台支持 `chatModel`。Research 和自定义 ACP 会话保持原模型。

桌面与 CLI 可交替使用同一个会话，同时写入会返回 busy。Ctrl-C 停止当前 CLI 发起的回合。退出窗口或关闭 CLI 后，daemon 继续执行。Agent 断线或 daemon 强退后，Loom 保留已提交的正文，恢复时标为 interrupted。以相同的 `--request-id` 重试 `research new` 时，CLI 复用研究 ID 和首轮执行，同时检查项目、Agent、模型和问题是否一致。回合默认最长 1 小时，可用 `--timeout-seconds` 改为至多 4 小时。运行状态的退出码为成功 0、执行失败 1、用法错误 2、Agent 断连或运行已中断 3、超时 124、用户停止 130。

### 审阅、检查与提交

Git 项目里的可写回合结束后，回答下方显示改动的文件数。打开后可以查看差异、撤销或恢复这一回合（之后又被改过的文件不会动）、点行号写评论并汇总到输入框，也可以切到「未提交」勾选文件提交。Loom 不推送。

为项目设置检查命令（例如 `swift build`、`swift test`）后，可手动运行，或在每个改了文件的回合之后自动运行。检查失败时，Loom 可把输出交回同一对话继续修复，到设定次数为止。检查命令以你的用户权限运行，不在 Agent 的沙箱里。

```sh
loom chat revert CHAT_ID --yes            # 撤销最近一回合的改动；--redo 恢复
loom project changes                       # 相对上次提交的改动
loom project checks add "swift build" --name 构建
loom project checks --auto on --rounds 3
loom project check                         # 立即运行
loom project commit --message "说明" FILE…
```

### Worktree

让几个 Agent 同时改同一个项目时，可以给每件事开一个 worktree：独立的目录和分支，互不影响。点输入框里的分支名，或在侧栏项目的右键菜单选「管理 Worktree…」，可以新建、合并、移除和恢复；侧栏、对话页头、输入框和终端都会标出 worktree 名称和分支名。

```sh
"$LOOM_BIN" worktree new queue-limit              # 分支默认为 loom/queue-limit
"$LOOM_BIN" worktree list
"$LOOM_BIN" worktree merge queue-limit            # 合并回它来自的分支；有冲突时不留下半成品
"$LOOM_BIN" worktree remove queue-limit           # 有未提交或未合并的内容时会拒绝，除非加 --yes
```

### 会话复用与审批

同一资料目录下，桌面与 CLI 共享 daemon 中的 Codex 和 Claude Code 会话。相同配置可复用执行进程，空闲五分钟后回收。切换权限、程序、工作目录或模型来源时，Loom 会重新建立执行进程。OpenCode 每回合使用独立进程。通用 ACP 程序也可在兼容回合间复用。可从 `loom chat logs ID` 查看运行进程的 opened / reused 记录，`agent doctor --json` 提供各适配器的 sessionLifecycle 和 toolApproval 能力。

Chat 处于「问我」时，Codex 或 Claude 向 Loom 请求审批时，桌面会在来源会话的输入框上方显示审批卡片（其他会话或终端页面可点「前往审批」跳转），列出命令或编辑参数、目标和本次允许／拒绝按钮；本次批准只回答当前请求。Codex 的 sandbox 内常规操作按其自身策略执行。前台终端使用 `loom chat send ID --access ask --question TEXT` 可回答 y 或 n；JSON 或重定向输入时，可由打开的桌面窗口审批。加 `--wait-for-approval` 可显式等待另一条 CLI 作答。没有审批客户端且未要求等待时会直接拒绝。只读 Research 和缺少可审核内容的请求直接拒绝。OpenCode 的 ACP 路径会请求单次编辑审批；切回 run 后使用逐回合授权和受限工具清单。审批记录保存决策、投递阶段及请求标识，待审批的完整参数可在同一资料目录的窗口或 CLI 查看。投递结果未知时不会自动重复授权。

### 后台接续与回退

用 `loom chat show ID --json` 或 `loom research show ID --json` 获取回合 ID。以下命令可在另一个终端执行。

```sh
loom run watch RUN_ID --json
loom run watch RUN_ID --after-seq 12 --json
loom permit list
loom permit allow APPROVAL_ID
loom permit deny APPROVAL_ID
loom run stop RUN_ID
```

`watch` 每条消息含序号，重新连接时传入最后已处理的序号。终止 watch 只会断开观察。审批 ID 指向一次具体操作，首个有效答复生效。设置里停用 Agent 后，进行中的回合可继续，也可用 Stop 结束。

默认资料根目录是 `~/Library/Application Support/Loom Native/`。首次使用 P2 前，请退出旧版 App 和 CLI。后台服务从旧 `loom.sqlite` 在线备份已提交的数据，核对完整性与记录数后启用 `runtime-v2/runtime.sqlite`。显式设置 `LOOM_DATA_DIR` 时同样在该根目录下隔离两版资料。旧版仍可打开原库；切换后两边的新增记录分别保留。需要导出新记录时，使用新 CLI 的 `chat show`、`research show`、`research sources` 加 `--json`。

安装在 Applications 的 App 优先使用随包 LaunchAgent；未获系统允许时，App 会直接启动包内的 `loomd`，功能不受影响；要在重启电脑后自动恢复后台服务，在「系统设置 → 通用 → 登录项与扩展」允许 Loom。临时签名（`CODE_SIGN_IDENTITY: "-"`）的本机构建无法注册该服务，App 会直接启动包内的 `loomd`；这种方式下重启电脑后需打开 Loom 才会恢复后台服务。开发构建和独立 CLI 可启动同目录的 `loomd`，也可先在终端执行 `loomd --profile DIRECTORY`，再用相同的 `LOOM_DATA_DIR` 连接。`loom runtime info` 显示已连接的进程、资料目录及 socket。

## 原生终端

从主窗口侧栏打开「终端」页面，在启动页选择已启用的 Agent 和工作目录，点「新建终端」进入该程序的交互界面。点「登录」直接运行该 Agent 的登录命令。每个会话显示为页面顶部的一个标签，离开页面后进程继续运行，回来时自动重新接入。终端里的工具权限和登录提示由对应的 CLI 处理。Chat 和 Research 沿用各自的结构化执行与权限设置。

离开终端页面、关闭窗口或点「断开」后，程序继续在 `loomd` 中运行。回到终端页面，选择原终端即可继续输入。点「结束进程」会终止该终端。一次只有一个窗口持有输入控制。可从命令行启动终端，再从窗口接入。

```sh
loom terminal new --agent codex --project PROJECT_ID
loom terminal new --agent opencode --login
loom terminal list --json
loom terminal stop TERMINAL_ID
```

支持 OSC 7501 的程序可以主动报告工作、空闲或等待状态。Claude Code 的三个可选状态通知默认关闭，可在终端页面「新建终端」旁的菜单或使用 `loom hook install claude` 启用，在下一个 Claude 交互终端生效。`loom hook uninstall claude` 撤销该 profile 的状态钩子。配置通过启动参数传给子进程，用户的 Claude 设置文件保持原样。

每个终端保留有限的内存回放。超出窗口时恢复当前可见文字和光标，较早滚屏和历史图片无法从快照恢复。重启后台服务会结束原终端。首次测试 P3 若提示后台版本过旧，请等现有任务结束，再退出旧版 Loom 与对应的 `loomd` 后打开新版。

## Research

```sh
"$LOOM_BIN" research new --project "$project_id" --agent codex --question "配置的覆盖顺序是什么？给出源码行。"
"$LOOM_BIN" research new --project "$project_id" --agent codex --plan --library --question "对比 Swift 网络库的重试与取消"
"$LOOM_BIN" research list
"$LOOM_BIN" research ask <研究ID> --question "哪个调用点使用了这个结果？"
"$LOOM_BIN" research sources <研究ID>
"$LOOM_BIN" research source <研究ID> --turn <回合ID> --index 1
```

无项目时运行于 Loom 管理的独立工作目录。Research 支持指定模型、读取历史和重试最近一次未完成的问题。项目引用显示为可点击的文件和行号；打开时重新校验路径、范围和内容指纹。文件行能定位只说明引用有效，结论是否得到支持仍可对照原文判断。聊天或报告在系统浏览器打开 HTTP(S) 链接。

新研究可以先列计划、限定来源（全部、只看项目、只看网页或指定网站），结果可以是报告或产品对比。产品对比会在报告后附一份资料库：产品、标签、功能，以及每个产品怎样实现。侧栏「资料库」（⌘4）汇总所有项目的 `docs/`、`research/` 中的 `*.library.json` 和 Research 里的资料库，可按产品、功能或对照表浏览。

```sh
"$LOOM_BIN" library list
"$LOOM_BIN" library show "ADE" --feature A01
"$LOOM_BIN" library check docs/research/ade.library.json
```

## 计划

侧栏「计划」（⌘3）有两部分：

- **任务**：记下要做的事，点「开始」会新建对话并填好任务内容，由你发送。对话结束后任务变为「待检查」，确认后标为完成。一个任务可以有多个对话。
- **计划文档**：阅读项目 `docs/plans/`、`plans/` 中的 Markdown 和 `TODO.md`、`ROADMAP.md`，可以把整份计划或其中未完成的项加入任务，也可以直接交给 Agent。

资料库里的功能也能「加入计划」，说明里会附上几个产品的做法。Agent 可以用命令行记下后续工作：

```sh
"$LOOM_BIN" task add "补上导出测试" --note "空列表也要能导出"
"$LOOM_BIN" task list
"$LOOM_BIN" task start <任务ID的前几位> --access auto   # 新建关联对话并立即执行
"$LOOM_BIN" task done <任务ID的前几位>
"$LOOM_BIN" plan list
"$LOOM_BIN" plan show docs/plans/README.md
```

`--project` 可以写项目 ID、目录名或路径；不写时使用当前目录所在的项目。

## 运行环境与验证

- 默认数据目录为 `~/Library/Application Support/Loom Native/`。`LOOM_DATA_DIR` 可指定测试目录。旧版源码和架构保存在 tag `archive/pre-swift-rewrite-2026-12-02`。
- `LOOM_CODEX_PATH`、`LOOM_CLAUDE_PATH`、`LOOM_OPENCODE_PATH` 可指定可执行文件绝对路径。doctor 输出发现来源、环境来源、协议、认证及模型访问状态。
- Codex 每次验证项目沙箱，并关闭 hooks、插件、apps 和配置的 MCP。Claude 使用受限工具集合，Research 仅启用 Read/Glob/Grep。Claude 受限模式跳过用户 settings；若所选可信环境没有定义连接信息，Loom 从用户 settings 的 env 中筛选 Anthropic 模型和连接变量，仅传给本次 Claude 子进程。诊断记录执行模式、工具类型和终态，省略原始 stderr 与凭据。
- `swift test` 检查资料库、恢复和源码边界。`python3 scripts/smoke.py "$(swift build --show-bin-path)/loom"` 使用测试协议进程验证停止、进程树回收、跨进程续聊、研究与引用，以及撤销、提交、检查和自动修复。
- `xcodebuild -project src/macOS/LoomDesktop.xcodeproj -scheme Loom -destination 'platform=macOS' -parallel-testing-enabled NO test` 验证原生窗口。可选真实桌面用例读取 `TEST_RUNNER_LOOM_UI_ACCEPTANCE_DATA`、`TEST_RUNNER_LOOM_UI_ACCEPTANCE_CHAT`、`TEST_RUNNER_LOOM_UI_ACCEPTANCE_RESEARCH`，分别指定下面真实测试创建的数据目录、Codex 会话与研究 ID。
- `python3 scripts/acceptance.py "$(swift build --show-bin-path)/loom" codex` 在临时项目上执行真实模型回合，会消耗账户额度。可替换成 `claude` 或 `opencode`。使用 `LOOM_TEST_CODEX_MODEL`、`LOOM_TEST_CLAUDE_MODEL` 或 `LOOM_TEST_OPENCODE_MODEL` 指定对应的测试模型。

[实施方案与验收记录](docs/plans/2026-12-02/04:58-swift-native-chat-research.md)

P0 的三种 CLI 启动场景可用 `python3 scripts/p0-matrix.py <loom>` 复跑；Launch Services 桌面场景使用 `python3 scripts/p0-desktop-matrix.py <loom> <Loom.app>`。两项都会请求真实模型。两回环服务的认证隔离测试为 `python3 scripts/p0-provider-check.py <loom>`。详见[运行时阶段记录](docs/plans/2026-12-02/18:39-swift-agent-runtime.md)。

P1 离线验收使用 `python3 scripts/p1-acceptance.py "$(swift build --show-bin-path)/loom"`。添加 `--live codex` 或 `--live claude` 会运行同宿主三轮真实模型问答及前台审批，消耗模型额度。测试只允许预先核对的临时项目操作。

P2 离线故障与接续验收使用 `python3 scripts/p2-acceptance.py "$(swift build --show-bin-path)/loom"`。加 `--ui` 可验证退出实际窗口后通过 CLI 审批，再打开窗口阅读同一回合。

P3 终端验收使用 `python3 scripts/p3-acceptance.py "$(swift build --show-bin-path)/loom"`。可选 `--login` 在隔离配置中打开真实 Agent 界面。

P4 离线协议验收使用 `python3 scripts/p4-acceptance.py "$(swift build --show-bin-path)/loom"`。加 `--live` 会调用真实 OpenCode 和 Copilot 模型，分别验证 OpenCode 两套后端和通用 ACP Chat。
