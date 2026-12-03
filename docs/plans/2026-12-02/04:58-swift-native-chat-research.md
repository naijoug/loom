# Loom 从零重建：SwiftUI、Swift CLI、Chat 与 Research

2026-12-02 · 实施入口 · 原生 Chat 与 Research 已进入本机试用，验收结果见第 7 节。第 1–6 节保留开工时的设计与复审记录。

## 1. 交付目标与归档边界

新 Loom 是 macOS 本机 Agent 工作台。用户可以在 SwiftUI 桌面或终端选择项目，与本机 Agent 对话，或提出研究问题，获得可以逐条核查依据的报告。首期只有 Chat、Research 及其必需的项目和 Agent 设置。

旧版源码和架构已由本地 annotated tag `archive/pre-swift-rewrite-2026-12-02` 指向提交 `cb9adb56a9a91dbf5631f0bfec568108b2d8618e`。用 `git show archive/pre-swift-rewrite-2026-12-02:README.md` 即可查看归档入口。归档覆盖这个提交中 Git 跟踪的文件。用户本机的工程、配置和历史数据均在归档操作之外。

重建时在当前仓库根目录搭建新项目。旧源码、构建、CI、文档和仓库指引随旧版退出活动树，历史查阅统一走 tag。新产品从空资料库启动，自行定义命令、事件、权限和数据格式。旧版兼容、迁移、双向读写、旧功能对齐均从实施和验收范围中移除。

## 2. Swift CLI 与桌面架构

**底层 CLI 可以用 Swift 实现。** SwiftPM 能将同一个库链接进命令行 executable 和 Xcode App target。Swift 的 Foundation 可配置子进程、工作目录和输入输出管道；需要精确控制进程组和信号时可通过 Darwin 接口实现。本机 arm64、Apple Swift 6.4.2 已编译临时 SwiftUI View 和 Swift 命令行探针，并用后者运行子进程、读取 stdout、验证退出码。真实模型、进程树回收和 App 安装仍在后续验收范围。[SwiftPM](https://docs.swift.org/package-manager/PackageDescription/PackageDescription.html) · [Foundation Process](https://developer.apple.com/documentation/foundation/process)

| 建议位置 | 职责 |
|---|---|
| `Package.swift`、`Sources/LoomCore/` | 定义项目、会话、研究、运行事件与错误。Chat 和 Research 各有服务，共用 Agent 运行器与仓储。Core 可在没有窗口的进程中调用。 |
| `Sources/LoomCLI/` | 生成 `loom` executable。解析命令、stdin 和 Ctrl-C，调用 Core。默认人读输出，`--json` 返回结构化结果；流式命令逐行输出 JSON，诊断写 stderr。子命令解析建议采用 [Swift Argument Parser](https://github.com/apple/swift-argument-parser)。 |
| `App/` | Xcode macOS App target 链接 LoomCore，以 SwiftUI 展示项目、会话、报告和源码行。应用级模型持有运行状态，视图切换可保留草稿和订阅。 |
| `Tests/` | 覆盖共享库、子进程 fixture、CLI 黑盒；App target 另设原生窗口交互测试。 |

**执行边界。** App 和 CLI 均直接调用 Core。发起运行的宿主持有其子进程和取消句柄。Agent 适配器负责探测可执行文件、生成参数、落实权限、解析文本和工具事件。首期接入 Codex 和 Claude Code。先用 Codex 打通纵向链路，再用 Claude Code 验证同一套产品接口，二者各自保留协议细节。首期不需要常驻服务。

**新数据模型。** 建议在独立的 Application Support 子目录中使用 SQLite。以项目、会话、消息、研究、问题、报告、引用和运行记录为主要实体。项目只登记规范路径，Chat 历史及 Research 产物均存入 Loom 自己的资料库。App 与 CLI 共用事务，同一会话或研究一次只允许一个活动运行；重试使用请求 ID 去重。宿主存活状态由 OS 租约判定，崩溃恢复将失去租约的活动运行标为中断。大日志单独限额保存，数据库保存索引；诊断在进入日志、数据库和错误展示前脱敏。开发测试用独立临时数据目录。

## 3. 两个首期功能

### Chat

用户选择项目、Agent 和权限，新建会话后可以流式阅读回答、展开工具活动、停止当前回合、再次发送或重开历史。默认只读；提供可写模式时，桌面逐回合确认，CLI 要求显式授权，两端均由 Core 校验适配器能力。会话和项目隔离，失败或中断保留已收到的正文与脱敏日志。续聊优先使用与本次项目、Agent 和权限匹配的原生会话；需要重建时说明原因，并以有预算的历史继续。

**验收场景**：桌面选项目提问 → 看到增量和工具活动 → 中止 → 从终端接着问 → 重启桌面看到完整历史。Codex 和 Claude Code 各自完成三轮连续问答。另测重复发送、切项目时迟到的事件、权限改变、无效 Agent 和不可写资料库。

### Research

用户输入问题，可选已登记项目、Agent 和模型。Agent 在只读能力下工作；无项目时使用受管空目录。一次研究由首问和后续追问组成，每问生成 Markdown 报告，包含结论、依据、引用和未解问题。项目内引用保存相对路径与行号，显示时重新校验项目边界、文件和行范围；外部 HTTP(S) 引用按链接展示。报告、证据和运行记录在重启后仍可阅读。允许停止并重试未完成的问题，保留已完成报告。网页抓取、多目标研究和自动实验留待后续需求。

**验收场景**：对临时项目提问 → 得到报告 → 点击引用定位到正确源码行 → 追问该依据 → 重启后读取两份报告。另测无项目研究、路径越界、文件移动后引用失效、停止后重试，以及研究期间项目内容未被写入。

### 拟议 CLI

以下命令用于定义首期操作，M0 固定选项和输出样本。创建命令返回 ID，桌面和 CLI 使用同一 ID 读取结果。

```sh
loom project add /path/to/repo
loom agent doctor codex
loom chat new --project <project-id> --agent codex
loom chat send <session-id> --stdin --json
loom chat show <session-id>
loom research new --project <project-id> --question "配置从哪里加载？"
loom research ask <research-id> --question "哪几行决定覆盖顺序？"
loom research show <research-id>
```

两个功能均提供列表、历史和运行诊断。耗时命令在前台输出进度，Ctrl-C 经 Core 停止本次运行，成功、执行失败、用法错误、Agent 断连或运行已中断、超时和用户停止分别返回 0、1、2、3、124、130。

## 4. 实施顺序与阶段出口

| 阶段 | 具体交付 | 可独立验收的结果 |
|---|---|---|
| M0　全新工程 | 核验归档 tag；从活动树移除旧版跟踪文件，保留本计划，建立新 README、开发指引、Swift Package、Xcode App 和 macOS CI。定义数据目录、schema、命令与事件样本；保留不受 Git 跟踪的用户文件，将个人工作区账号路由写入新的仓库指引。 | 一份干净 checkout 仅用 Xcode/Swift 工具链即可构建。SwiftUI 窗口能从 Finder 打开，`loom --help` 可在终端运行，空资料库可创建。 |
| M1　真实 Agent 执行 | 基于 M0 完成可执行文件发现、启动诊断、结构化参数、cwd、并发读 stdout/stderr、事件流、只读权限、取消、超时与日志预算。通过 fixture 测试拆分 UTF-8、大输出、子进程持有管道和宿主退出。 | Finder 启动与终端启动均能定位同一 Agent。Codex 和 Claude Code 各跑一次真实只读请求，并通过第 6 节的权限反例；停止、超时和强退后验证子进程归属及回收，错误只产生一个终态。 |
| M2　先完成 Chat | 基于 M1 连通数据库、命令行发送和原生会话页。实现历史、续聊、工具显示、停止和授权；打通桌面与 CLI 交替使用。 | 跑通第 3 节 Chat 场景并保留证据；验证两个入口竞争同一会话、重启恢复、数据库失败和长记录渲染。该阶段可单独交付可用 Chat。 |
| M3　再完成 Research | 基于 M1/M2 的运行器和存储创建独立研究服务，接入 CLI 和 SwiftUI。实现报告、引用校验、源码查看、追问和作业重试。 | 跑通第 3 节 Research 场景并保留证据；分别记录两个 Agent 的首问、引用和追问结果，并验证无项目流程、无效引用、权限限制及切页状态。 |
| M4　原生试用交付 | 在声明支持的系统上生成可安装 App 和独立 CLI；检查安装路径、Finder 环境、键盘与中文输入法、流式长文本和失败诊断。记录实测 Agent 版本、支持能力及系统范围。 | 从干净安装分别用 App 和 CLI 完成两个功能；执行 `swift test`、CLI 黑盒和 Xcode UI 测试，分类记录通过项和环境阻塞。正式分发时再执行对应签名、公证和发布检查。 |

## 5. 风险与决策

- **停止子进程。** Swift Task 的取消只表达意图。M1 为每次运行建立独立进程组，先请求终止，超时后强制回收；用持有管道的孙进程测试。宿主 SIGKILL 后若无法可靠清理，优先实现跟随宿主生命周期的轻量监督进程。
- **权限和登录。** 只读 Research 只开放给实际可执行该策略的适配器。M1 分别从 Finder 和终端验证 PATH、可执行文件路径、登录和工作目录；以受控目录中的真实读写结果判断权限。
- **流式写入竞争。** 数据库事务与运行所有权统一放在 Core；按批次落盘并刷新 UI，避免每个 token 引发整页更新。M2 验证两个进程同时发送、磁盘写入失败、强退重开。
- **首批平台假设。** 建议 macOS 14+、先验 Apple Silicon，M0 核实实际可测最低版本，M4 据实公布。首期验收覆盖 Codex、Claude Code，分别记录 Chat 与只读 Research 能力。外部发布渠道不阻塞本地开发与试用。
- **证据。** 各阶段分别记录离线测试、真实模型、原生窗口和安装产物的结果。当前已验证归档 tag、最小 Swift 可行性探针以及两个本机 CLI 的无推理握手，M0–M4 均待实施。

## 6. 技术复审与开工决策（2026-12-02）

**结论：可以进入 M0。** 首个实施切片是从空工程通过两种协议分别完成一次可中止的只读问答，由终端和极简 SwiftUI 窗口读取同一条记录。M1 验证进程、权限和协议之后，再展开完整 Chat 与 Research 界面。下面的协议和验收决策替代初稿中泛称的“Agent 运行器”。

### Swift 生态取舍

| 调研对象 | 已核实的实现 | Loom 的取舍 |
|---|---|---|
| Apple Foundation Models | 一个 LanguageModelSession 保存 transcript；向会话注册带类型参数的 Tool，模型请求工具时由框架调用 Swift 实现并接收结果。[会话](https://developer.apple.com/documentation/foundationmodels/languagemodelsession) · [工具](https://developer.apple.com/documentation/foundationmodels/expanding-generation-with-tool-calling) | 借鉴会话、工具事件和结果类型。当前需求由两个本机 CLI 提供模型和工具，首期无需引入模型层框架。 |
| SwiftedMind/SwiftAgent | 以模型 Adapter 处理响应，把工具调用和结果关联到 transcript，并将可恢复的工具错误反馈给模型。核对版本的 Package 要求 macOS 26，与 Loom 拟定的 14+ 有差距。[Adapter 源码](https://github.com/SwiftedMind/SwiftAgent/blob/48bfda9219a5014c117aff3294e7987e17218a9d/Sources/OpenAISession/OpenAIAdapter%2BStreaming.swift) · [包定义](https://github.com/SwiftedMind/SwiftAgent/blob/48bfda9219a5014c117aff3294e7987e17218a9d/Package.swift) | 工具卡片可以按调用 ID 关联参数、进度和结果。将来若增加由 Loom 自己调用模型并执行工具的 Agent，可重新评估该层。 |
| 社区 codex-agents-sdk-swift | 用 actor 管理 JSON-RPC 请求 ID 和待回复 continuation，将服务器事件通过 AsyncThrowingStream 交给调用方。[客户端源码](https://github.com/kiliczsh/codex-agents-sdk-swift/blob/35060797946e0852dcee20375634809aa93dc28c/Sources/CodexAgentSDK/CodexAppServerClient.swift) | 参考握手、消息分派和断线清理；只映射首期实际消费的方法和事件。 |
| 社区 claude-agents-sdk-swift | 会话 actor 通过双向 stream-json 发用户消息、初始化和 interrupt；后台读循环区分模型消息与控制请求。[会话源码](https://github.com/kiliczsh/claude-agents-sdk-swift/blob/0f104054c987cc0780a102cc9b8a9a13a7b49b37/Sources/ClaudeAgentSDK/Session/ClaudeAgentSession.swift) | 参考控制消息与内容流分流。两个社区包均声明支持 macOS 14；源码中的强制停止针对单个 PID，进程树回收仍由 Loom 在 M1 独立验证。[Codex transport](https://github.com/kiliczsh/codex-agents-sdk-swift/blob/35060797946e0852dcee20375634809aa93dc28c/Sources/CodexAgentSDK/CodexProcessTransport.swift) · [Claude transport](https://github.com/kiliczsh/claude-agents-sdk-swift/blob/0f104054c987cc0780a102cc9b8a9a13a7b49b37/Sources/ClaudeAgentSDK/Transport/ClaudeProcessTransport.swift) |

### 两种协议，一个产品接口

Codex 把工作拆成 thread、turn、item，对宿主发送工具和文本事件；Claude Code 在每轮内收集上下文、执行工具、检查结果，再决定继续或结束。Loom 发起用户回合，呈现两个 Agent 实际做过的工作。模型选择下一次工具调用、执行和回传结果的循环留在对应 CLI 内。Research 在此之上增加只读策略、报告格式、引用校验与持久化。[Codex App Server](https://developers.openai.com/codex/app-server/) · [Claude Code 工作方式](https://code.claude.com/docs/en/how-claude-code-works)

- **Codex。** 由本次运行启动私有 stdio app-server，执行 `initialize` → `initialized`，再发 `thread/start` 或 `thread/resume`、`turn/start`；将 `item/agentMessage/delta` 和 item 生命周期映射为增量与工具状态。停止先发 `turn/interrupt`，以 `turn/completed` 的状态收口。与单向 `exec --json` 相比，桌面和 CLI 可共用同一套增量与中断协议。协议随本机版本变化，M0 固定最小 schema 样本，版本不支持时在 doctor 中报告。[官方协议](https://developers.openai.com/codex/app-server/)
- **Claude Code。** 使用 `claude -p --verbose --input-format stream-json --output-format stream-json --include-partial-messages`，通过 stdin 发送结构化输入。按块 ID/索引累积增量，避免最终 assistant 消息重复追加正文；区分 result、工具事件和控制消息。持久化本次 session ID，续聊显式指定 `--resume <id>`。先发协议 interrupt，再按超时阶梯回收进程。保留 CLI 自己的登录流程；诊断只报告可用性。[非交互运行](https://code.claude.com/docs/en/headless) · [CLI 参考](https://code.claude.com/docs/en/cli-reference)
- **Core。** 请求带 Loom 的 conversation ID、request ID、Agent、工作目录、权限及可选 provider session ID。每次运行获得 run ID、事件流和取消操作。事件最小集合为 started、textDelta、toolStarted、toolFinished、finished；终态区分成功、失败、取消和中断。日志事件独立限量，正文与终态不能被静默丢弃。持久化时正文、工具状态与序号在同一事务提交；唯一请求键重复时返回原运行。成功启动后连接断开时保留已提交输出，标记中断，交由用户显式重试，防止重复执行工具。
- **权限。** 在新建和续聊时都应用本轮权限。Codex 验证只读 sandbox、审批策略及可能继承的 MCP／扩展。Claude 在当前版本以 `--restricted`、`--strict-mcp-config` 和 `--tools Read,Glob,Grep` 作为只读候选，核查 hooks、插件和托管配置的实际效果；`--allowedTools` 仅表示工具可免询问。M1 用可丢弃的项目测读取成功、要求创建标记文件被拒、通过命令或扩展写入同样被拒、标记文件始终不存在。权限未知或版本不支持时禁用该模式；单个 Agent 的结果单独记录，不能代表另一个。
- **源码证据。** Research 将报告正文与结构化引用分存。每条项目引用至少记录项目 ID、相对路径、起止行与读取内容指纹。打开时重新检查实际路径边界和内容；同名文件改动后标为“来源已变化”。模型编造路径或行号时保留原报告并标为无效。M3 使用带已知答案的小项目，验证引用确实指向支持结论的代码，另外覆盖路径存在但内容无关的案例。

### 本轮证据及余下的门槛

| 项目 | 已执行 | 实施阶段仍须取得的证据 |
|---|---|---|
| Codex CLI 0.172.0 | 临时工作目录启动 stdio app-server，收到与请求 ID 匹配的 initialize 结果并正常退出。用当前 binary 导出的 schema 确认 thread start/resume、turn start/interrupt、文本增量和终态类型存在。 | 真实文本、工具活动、写入被拒、中断、跨宿主重启续聊。 |
| Claude Code 2.1.333 | 临时工作目录以候选只读参数启动；经双向 stream-json 发送 initialize 控制请求，收到匹配 ID 的 success 并正常退出。 | 同上，另测 partial 与最终消息合并、恢复同一 session 和取消后再发。 |
| Swift 与分发 | 已核对本机工具链、相关包源码和部署目标；本轮协议探针仅初始化，没有提交模型问题。 | M0 从干净工程构建 App／CLI；M1 对正常退出、超时、强退后仍持管道的后代分别测试；M4 在最低支持系统从安装产物复测。 |

若真实账号暂不可用，可以继续离线协议、存储和界面开发；对应 Agent 的真实回合单独记录为待验。开工没有必须由用户拍板的技术选项。

## 7. 本轮实施与验收（2026-12-02）

工作树已从旧版跟踪文件切换到新的 SwiftPM／Xcode 工程；原归档 tag 仍指向 `cb9adb5`。LoomCore、SwiftUI 窗口与 CLI 已实现。用户数据存于独立 SQLite 资料库。项目内只读调研使用外部 Agent 的受限执行方式，Loom 自行验证并存储引用。开发、测试与运行入口见 [README](../../../README.md)。

| 验收项目 | 实际结果 |
|---|---|
| Chat／真实 Codex 0.172.0 | 使用临时项目读取数值 37，连续两个独立 CLI 进程原生续聊得到 38 和 39。Ctrl-C 返回 130，中止后可再发；在原生窗口选中同一会话，真实 Codex 读取项目后回答 `Result=42`，CLI 可读回。完整回归使用显式模型 `gpt-6.2-sol`；默认模型一次较慢的验收触及测试程序的 150 秒上限。 |
| Research／真实 Codex | 对同一合成项目生成报告，指出声明在 `Config.swift` 第 2 行，实际校验并读回包含 37 的源码。要求创建的测试文件未出现，报告记录只读执行被拒。续问、历史读取、原生窗口打开来源均通过。 |
| Claude Code 2.1.333 | 实际 binary 握手通过。通过本机回环的合成 Messages API 驱动真实 Claude Code，完成三轮 Chat、Research 首问与追问，观察到 Read 工具结果和可定位的引用，模型可用工具列表未包含 Bash／Write。用户配置的模型网关 `127.0.0.1:18787` 实测拒绝连接，真实模型推理仍待该网关恢复。 |
| 离线恢复与隔离 | `swift test` 验证项目登记、跨仓储互斥、中断恢复、幂等和引用边界。CLI 黑盒验证双进程竞争、重复请求、普通停止、超时、强杀宿主后回收 sleep 孙进程、无项目调研、失败重试和跨进程读回。 |
| 原生 UI | Xcode UI 测试覆盖 Chat／Research 草稿切换、实际窗口发送、历史与引用弹层；另以真实 Codex 完成跨 CLI／窗口续聊。 |
| 试用产物 | 从仅含版本控制文件的干净源码快照构建 App 和独立 CLI，在 arm64 macOS 27.2.1 验证本机签名和 Launch Services 打开 App 初始化空资料库。macOS 14 为部署目标，尚缺该系统版本实机验收。外部分发的 Developer ID 签名、公证和远端 CI 尚未执行。 |

**与初稿的实现取舍。** CLI 使用小型 Swift 参数解析器；仓储将有界诊断与工具活动一并写入 SQLite，避免落盘原始 stderr；进程组监督使用一小段 Darwin C，通过宿主 PID 与子进程组处理强退。App、CLI、两个协议适配器和全部业务逻辑由 Swift 实现。

## 8. 审查修复与复验

- 研究创建请求和研究 ID 在同一事务内绑定，旧版首问请求从现有回合恢复。四进程并发、重复提交、参数冲突、旧资料库升级均已回归。
- 桌面查看外部活动回合时检查 OS 租约；原生窗口测试在没有新数据库写入时释放租约，验证出现重试按钮。重试不会清空输入框，新输入也不会被一次较早的发送失败覆盖。
- 两个 Agent 的停止宽限期共用正常消息处理路径，离线协议回归覆盖末尾正文和工具结果。CLI 的执行失败与断连分别为 1、3。Codex 仅在提交新回合前收到与目标线程完全匹配的缺失回复时重建线程；真实 Codex 通过有界历史回放答出 42，权限错误和已提交的失败回合由测试确认不会自动重发。
- 新引用使用规范行号，既有报告中的前导零可读，正文链接和来源列表遵循同一解析规则。同文件的引用一次读取，源码读取与摘要计算在 SQLite 写事务外完成，引用与终态仍原子提交。
- 本轮 Codex 和 Claude Code 均通过真实三轮 Chat、停止后再发、Research 首问、已验证源码读取和追问。Claude 的本机模型网关已恢复，上节所记的环境阻塞是上一版验收结果。
