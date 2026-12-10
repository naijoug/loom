# Loom 原生 Agent 运行时：常驻守护进程、用户环境与双运行时

2026-12-03 修订。P0、P1 已推送，P2–P4 已在本地实施。阶段验收见第 9–13 节。基线为 `orca/swiftui-native-rewrite-chat` 分支的 `6b51757` **加当前工作树改动**。此前的 Chat、Research、Agent 自动检测与设置页已进入试用。[前序实施及验收记录](04:58-swift-native-chat-research.md) · [三项目源码调研](../../research/local-agent-discovery.md)

**P0 的交付目标。** 同一台 Mac 上，用户从 Finder、普通终端或另一个 Agent 的终端打开 Loom，都应当能选中自己已经装好、登录并启用的 Agent，直接发送第一个问题。设置页保留名称、状态和即时生效的开关。后台接续、交互审批、终端和通用协议分别验收，均不阻塞这次环境修复。

## 1. 基线与证据

原计划记录了 12 月 2 日 18:00 的对照：以临时项目 `Config.swift`（`let answer = 37`）做只读 Chat。Codex 0.172.0 在继承终端环境和 `env -i` 两种情况下均答出 37；Claude Code 2.1.333 在前者返回 401，在后者通过 Read 工具答出 37。当时三个 CLI 的 doctor 均显示 ready。另一次验收中 Claude 和 OpenCode 的真实回合也有通过记录。启动环境、模型及网关可用性影响结果；`env -i` 是对照组，Finder 启动仍须单独验收。本次修订核对了代码及 CLI 帮助，未重跑上述真实回合。

| 已核对的现状 | 对新计划的约束 |
|---|---|
| 设置页已支持 Codex、Claude Code、OpenCode，开关即时保存。程序从 PATH 和已知目录发现；未找到时才出现文件选择器。[设置页](../../../src/macOS/App/AgentSettingsView.swift) · [发现与配置](../../../src/Core/LoomCore/AgentSettings.swift) | 接着做登录 shell 补查、状态诊断与环境一致性；普通用户始终无需填写路径。 |
| 子进程以父环境为基础。`applyClaudeProvider` 检查四个连接变量，任一已定义就跳过用户 settings 的 provider 补入。仅设置模型变量不会触发该判断。开发脚本直接启动 App 二进制。[启动与认证](../../../src/Core/LoomCore/Transport.swift) · [预览脚本](../../../scripts/debug.sh) | 401 对照与该分支一致，但无法据此推断所有终端都失败。P0 要分开验证程序发现、连接信息来源和真实模型访问。 |
| Codex 每轮校验 sandbox、审批策略和 MCP；Claude 使用受限工具及 stream-json；OpenCode 2.x 使用独立服务、按调用生成配置并验证有效权限。doctor 对 OpenCode 校验工具权限清单，对前两者验证协议握手。[适配器](../../../src/Core/LoomCore/Adapters.swift) · [OpenCode](../../../src/Core/LoomCore/OpenCode.swift) | 保留已验证的只读行为。能通信、登录状态、选定模型可用三项分别取证。 |
| 每个回合由发起宿主持有；监督进程回收子进程组，SQLite 与文件租约支持跨进程读历史、互斥及中断恢复。当前只有上一轮完成且配置匹配时才尝试原生续聊，中断后使用有预算的本地历史。[运行服务](../../../src/Core/LoomCore/Service.swift) · [仓储](../../../src/Core/LoomCore/Store.swift) · [进程监督](../../../src/Core/LoomSystem/supervise.c) | 跨入口读历史已可用；P2 新增的是接入**同一个活动回合**。普通窗口断开、daemon 死亡、原生线程失效需要不同处理。 |

## 2. 参考实现的取舍

- **Orca 用于程序发现。** 先整理用户 shell 的 PATH，再检查已知命令和安装位置；高级覆盖与普通开关分开。Loom 的实际执行与检测应使用同一份环境，使通过 shebang 启动的 Node 程序也能找到依赖。[Orca 安装检测源码](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/preflight/installed-agent-detection.ts)
- **Paseo 用于结构化会话。** Provider 暴露统一能力，各自选择传输。核实的版本中 Claude 使用 Agent SDK，Codex 使用 app-server，OpenCode 有本地 HTTP 服务管理器。Loom 可继续沿用已工作的 Swift 适配器，通过 P4 对照测试决定 OpenCode 是否切换到 ACP。[Paseo Provider 注册表](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/server/agent/provider-registry.ts) · [OpenCode 服务管理器](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/server/agent/providers/opencode/server-manager.ts)
- **Herdr 用于终端生命周期。** Herdr App 对应的 herdr-core 由 holder 持有 PTY，OSC 7501 由运行中的程序主动上报状态。Loom 可借鉴持有、重连和有限缓冲设计。安装列表来自本机检测，Research 的权限与证据来自结构化执行。[Herdr holder](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/holder.rs) · [状态解析](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/status.rs)

首期平台为本机 macOS，保留 SwiftUI、Swift CLI 和 LoomCore。远程主机、relay、worktree 编排、多 Agent 协作和 Tauri 历史迁移均在本计划范围外。

## 3. P0　修复环境与认证

**改动入口**：在 LoomCore 引入共享的 `ShellEnvironment`，由 [AgentSettings](../../../src/Core/LoomCore/AgentSettings.swift) 的发现逻辑和 [Transport](../../../src/Core/LoomCore/Transport.swift) 的启动逻辑使用；桌面设置页与 CLI doctor 读取同一探测结果。

1. **快速显示，后台补查。** 首屏立即显示当前 PATH 和已知目录的结果。后台 actor 从系统账户记录取得登录 shell，以固定参数、受控工作目录和最小种子环境启动，避免继承另一个 Agent 的临时会话身份。先尝试非交互登录；确有缺失时再按 shell 类型补查交互登录。两次共用建议 5 秒总预算、限量输出和进程组回收。用随机首尾标记及小型 helper 读取允许的变量，兼容启动横幅、多行值和不同版本的系统工具。
2. **明确来源与优先级。** 非标准安装由用户通过文件选择器指定；自动发现使用登录 PATH、已知安装目录，并保留独立测试所需的 `LOOM_*_PATH`、`LOOM_DATA_DIR` 显式覆盖。缓存标注来源、刷新时间和失败原因；超时、解析失败时继续使用已验证的快速发现结果和干净基础环境；必要的 provider 配置缺失时显示可操作的诊断。重新检测、切换程序或账户配置时使快照失效。子进程使用同一快照及所选程序所在目录。遇到仅为 alias/function 的名称时报告诊断，启动始终传可执行文件和参数数组。
3. **认证以来源为单位。** 保留受支持的 CLI 自身登录和用户 provider 配置；选择端点时必须同时确定匹配的认证来源。父宿主独有的 token、网关、嵌套会话标志不自动进入默认配置。普通终端显式导出自有网关的工作流作为单独的“当前终端环境”模式验证，GUI 从其他宿主启动时仍采用用户环境。代理、CA、HOME、XDG 及 CLI 配置目录按允许的用途传递。快照仅驻内存；日志记录来源类别和错误分类。
4. **逐个适配器替换。** Claude 先用合成网关对照 CLI 登录、用户 settings 中的 provider、终端显式覆盖及受限 Research。CLI 能自行加载用户配置且权限反例通过后，才移除 `applyClaudeProvider`；仍需要桥接时仅传同源的一套连接变量。Codex 保留每回合 sandbox 校验，OpenCode 保留独立服务和有效权限预检。默认 Chat 沿用现有只读及逐回合可写授权；“我的 Agent”加载用户扩展是单独的配置档决策。
5. **诊断分级。** 设置页行内可显示“已安装 / 未检测到 / 已停用”。按需检查协议，通过 CLI 支持的命令读取登录状态；自定义网关无法静态确认时显示“模型待验证”。用户主动点击“测试模型”才发送有额度成本的最小请求，显示本次模型、结果和脱敏错误。保留 `loom agent doctor --json` 既有字段，扩展信息使用新增字段。预览脚本准备 Finder 等价的 Launch Services 启动，并保留独立数据目录和精准 stop。

**P0 验收**：同一个临时项目、相同 CLI 版本及模型，在 Finder、普通终端、Agent 宿主终端、干净环境四个入口分别跑 Codex、Claude Code、OpenCode。每格记录发现来源、握手或权限预检、认证证据、Chat 回答和 Research 引用。另跑“只有登录 shell 可见的安装”“shell 输出噪声或挂起”“错误父宿主凭据 + 正确用户配置”“已安装但模型被拒”四个反例。用两个回环假服务验证错误端点收不到请求；真实回合使用临时源码并核对只读写入被拒。受环境阻塞的格子保留具体原因。

## 4. P1　会话生命周期与审批

`AgentRuntime` 提供 start/resume，返回持有适配器进程的 `RuntimeSession`；后者提供 send、interrupt、answerPermission、close 及单一有序事件流。产品 conversation ID、每次提交的 request ID、执行 run ID、provider session ID 各自独立。能力表声明续聊、工具事件、取消、审批及经验证的只读模式。Chat 和 Research 延续各自的数据与权限约束。

- Codex 与 Claude 先验证同宿主、同配置的三轮会话复用进程。执行文件、cwd、模型来源或权限档变化时重新创建兼容会话；空闲超时后回收。OpenCode 的独立 run 路径继续按回合启动。失效线程仅在确认尚未提交新回合时重建；已提交后断线保存部分正文并标为中断，重新执行由用户显式发起。
- 异步读循环持续排空 stdout/stderr，有输出上限及背压；停止先发协议中断，在宽限期内继续提交尾部文本和工具结果，再回收进程组。宿主会话的事件循环负责路由回执、通知和 provider 主动发起的审批。
- 可写 Chat 先取得回合授权，再由 PermissionBroker 处理 provider 提出的具体操作。Codex 以本机稳定 schema 中的审批请求为准，Claude 2.1.333 的帮助提供 `--permission-prompts host`，需用双向控制帧验证。OpenCode 与其他适配器仅展示实测能力。只读 Research 直接拒绝写入、命令执行和授权升级。
- 审批绑定 `runID + attempt + providerRequestID`，展示工具、目标和可用的改动摘要。默认仅本次允许或拒绝；首期不保存跨会话的永久批准。首次有效答复获胜，重复相同答复可读回结果；冲突、过期和旧 attempt 的答复均不能推进执行。同步记录已决、已投递和投递结果未知；daemon 崩溃后禁止据此重发工具。建议最长等待 10 分钟，并受回合剩余预算约束。只读档、非交互式 CLI 且无可用审批客户端时直接拒绝。P1 的 App 或前台 CLI 处理自己发起的请求，P2 才开放跨客户端作答。

**P1 验收**：同一配置复用、换权限重启、运行中停止保留尾部、审批允许/拒绝/超时、重复答复、两客户端竞争的单元模型，以及已提交断线零自动重发。进程树回收继续使用现有监督 fixture。各 Agent 的协议和真实模型结果分别记录。

## 5. P2　后台接续、持久化与切换

**目标路径**：SwiftUI / CLI → 本机 Unix socket → Swift `loomd` → 结构化适配器或 PTY。LoomCore 继续保存研究报告和引用。daemon 成为新运行时资料库唯一写入者，进程监督以 daemon 为宿主。

| 契约 | 实施约定与验收 |
|---|---|
| 启动与身份 | 增加 SwiftPM daemon 产品、Xcode 随包 helper 和 LaunchAgent plist。安装版按 `SMAppService` 注册状态处理已启用、待用户批准、不可用；开发及独立 CLI 支持显式前台 daemon。每个 profile 只允许一个 daemon，两个客户端同时冷启动应连接到同一实例。私有运行目录、0600 socket、双方校验对端 UID；派生短 socket 路径以适应 Darwin 路径长度限制。只在确认拥有实例锁且旧监听者已失效时清理残留 socket。[Apple Service Management](https://developer.apple.com/documentation/servicemanagement/smappservice) |
| 协议与幂等 | 每行一个 JSON-RPC 2.0 消息，首包协商主版本、能力和帧大小。方法组包括项目、Agent 设置、Chat、Research、停止、订阅和审批。JSON-RPC 的 id 仅关联传输回执；变更命令另带持久 request ID。重复相同请求返回原资源/run，载荷冲突报错。响应丢失后可安全重试；版本不兼容时返回升级提示并停止写入。 |
| 已提交事件 | 为每个运行分配单调递增 seq；正文增量、工具或审批事件、投影及终态同事务提交，提交后广播。唯一键为 `(runID, seq)`。停止绑定具体 attempt。每次运行只能有一个终态。已有 SQLite 表只是起点，实施时新增可靠事件日志并给旧历史明确的快照起点。 |
| 订阅与重连 | `run.subscribe(runID, afterSeq)` 先在同一串行边界登记订阅并取得高水位，补发其前的已提交历史，再排出边界之后的实时事件。客户端按 seq 去重，发现缺口重新补读；过旧游标返回快照及其 seq。慢客户端断开后可续订，不能因其背压阻塞 Agent。UI 退出只解除订阅；daemon 被杀则持有的进程终止，重启后将未结束回合一次性标为 interrupted。 |
| 审批与设置 | App 和 `loom permit list/allow/deny` 经同一 broker 操作。短暂断连允许在剩余审批期限内重接；期限到或运行终止时拒绝。禁用 Agent 即时阻止新运行；已开始的运行继续按原权限执行，用户可显式停止。历史记录始终可读。 |

**切换与回退演练**：先让 daemon 在临时 profile 通过契约测试；试用升级时先退出旧 App/CLI，核对活动租约已释放，通过 SQLite 在线备份获得一致副本（含 WAL 已提交内容），校验项目、回合、报告、引用和请求去重键。新 schema 和版本标记写入独立 profile；新 App/CLI 全部读写切到 daemon 后，再退休新模式中的旧 writer 路径。旧程序继续识别原 profile；仅新客户端获得新运行时目录。安装及回退测试要验证默认路径确实隔离，显式指定 LOOM_DATA_DIR 时也避免把旧 binary 指向新库。切换失败可重开原 profile；切换后产生的新记录保留在新 profile，回退说明须列明可读取或导出的方式。旧 Tauri 归档保持独立。

**P2 验收**：双客户端冷启动；关闭 App 后 CLI 收到同一 run 的后续增量；重开窗口补流且顺序一致；故障注入覆盖“写库前”“提交后广播前”“回执丢失”“审批投递后崩溃”；不同 profile 隔离；旧客户端、协议不匹配、注册未获准、daemon 强退及回退后两份数据均可核对。

## 6. P3　原生终端；P4　ACP 扩展

**P3** 在 daemon 中用 PTY 持有真实 TUI，SwiftUI 通过 AppKit 终端视图处理输入、尺寸和输出。终端字节保留有限缓冲，重连从快照/偏移恢复；进程退出与 UI 断开分别记录。优先消费 OSC 7501，未报告时显示未知状态。可选的 `loom hook` 仅安装用户同意的条目，按终端和运行校验归属，可单独卸载；终端状态不能批准结构化工具请求。验收覆盖一次真实登录交互、中文输入、调整窗口、关闭后重连及卸载恢复。[SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)

**P4** 在 P1 的会话接口上先做 ACP 原型，使用 initialize、session/new、session/prompt、session/update、取消及协议定义的权限交互。根据双方能力协商原生续聊和模型选择。通用注册项保存稳定 Agent ID、启动器和协议能力，保持现有三个 Agent ID 可读。与现有 OpenCode 2.x run 适配器并行对照，首问、追问、取消、源码引用和只读反例通过后才切换。另选一个实际安装的 ACP Agent 验证通用性；只有终端能力的工具继续作为终端入口。ACP 原型依赖 P1，跨客户端续订验收依赖 P2。

## 7. 可独立交付的阶段

| 阶段 | 改动与相邻模块 | 交付条件 |
|---|---|---|
| P0a 发现与环境 | LoomCore、AgentSettings、Transport、桌面刷新、预览脚本 | 第 3 节发现与回退矩阵通过；只点开关的交互保持可用。 |
| P0b 认证与 doctor | 各适配器、CLI doctor、设置诊断、acceptance | 三种 Agent 分开记录四入口结果；保持只读反例、既有历史和默认模型。P0 可独立试用。 |
| P1 会话与审批 | AgentCall/Transport、Service、CLI、SwiftUI | 第 4 节回归通过；不支持交互审批的适配器显示具体限制。 |
| P2a 持有与协议 | Package.swift、project.yml、新 daemon target、事件存储和订阅 | 前台 daemon 与隔离 profile 的幂等、补流、崩溃及并发测试通过。 |
| P2b 客户端切换 | App、CLI、打包、LaunchAgent、资料库切换 | 第 5 节跨入口、安装产物及回退验收通过。 |
| P3 / P4 | 终端视图、PTY 持有者 / ACP 适配器及能力注册表 | 分别按第 6 节验收；每条路径可独立试用和回退。 |

基础命令沿用 `swift test`、`swift build`、`scripts/debug.sh build`。CLI 进程回归使用 `scripts/smoke.py`，真实验收使用 `scripts/acceptance.py` 加 `LOOM_DATA_DIR` 隔离的临时项目，UI 通过 Xcode Loom scheme。每条真实记录写明源码基线、启动方式、系统/CLI/模型版本、运行模式、断言结果和阻塞原因。使用 fixture 的断言、真实模型证据及安装包测试单列。最低部署目标 macOS 14 的实机验收和发行签名另记。

## 8. 产品决策与开工边界

- **P0 的默认行为。** 默认保留自动发现、已有 CLI 登录以及当前每回合写入授权。恢复用户 provider 不依赖开放 hooks 或 MCP。
- **“我的 Agent”配置档**建议显式选择，用于需要用户插件、MCP 或项目 hooks 的 Chat。是否改为所有新 Chat 的默认，留到隔离验收和产品确认。Research 始终使用能力已经验证的只读档。
- **首轮优先 P0–P2。** 需要在 App 内完成登录/操作纯 TUI 时再排 P3；需要接入更多结构化 Agent 时优先评估 P4。首期传输范围限定本机。

## 9. P0 实施及实测记录

工作树已接入共享登录环境、后台补查、显式终端模式、三级诊断及按需测试模型。程序发现和进程启动使用同一份有来源的内存快照。进程日志只新增环境与程序发现来源类别。受限 Claude 的 user settings 连接变量桥接仍保留；启用用户 hooks/MCP、逐工具审批及跨宿主后台接续属于后续阶段。

| 启动样本 | Codex 0.172.0 | Claude Code 2.1.333 | OpenCode 2.4.3 |
|---|---|---|---|
| 干净环境 CLI | Chat / Research 通过 | 通过 | 通过 |
| 普通登录 shell（PTY stdin） | 通过 | 通过 | 通过 |
| Agent 宿主进程 + 错误父网关/凭据 | 通过 | 通过 | 通过 |
| Launch Services 打开原生 App，XCTest 接入窗口操作 | 通过 | 通过 | 通过 |

测试在 Apple Silicon、macOS 27.2.1 运行。Codex 指定 `gpt-6.2-sol`，Claude 沿用用户当前自定义 provider 的默认模型，OpenCode 指定 `opencode/deepseek-v4.1-flash-free`。每格均运行实际 Chat 读出 37、Research 读出 37 并校验 Config.swift 引用、检查写入标记文件未出现。三个 CLI 入口分别核对 doctor：环境为 login-shell，Codex 与 OpenCode 由已知安装位置找到，Claude 由登录 PATH 找到。Codex 账号状态为 logged-in，Claude 为 custom-provider，OpenCode 静态登录状态为 unverified；真实回合另行验证模型访问能力。GUI 格通过 Launch Services 启动并驱动窗口，不把清空环境当成 Finder 测试。[CLI 矩阵](../../../scripts/p0-matrix.py) · [桌面矩阵](../../../scripts/p0-desktop-matrix.py)

- **配置与回退。** zsh 登录目录含空格、交互配置中的版本管理器路径、启动横幅、含换行变量、损坏/超大输出及挂起后回收后代均有测试。另以真实 bash 和已安装 Claude 验证用户 settings 的 provider。当前机器未装 fish，未取得 fish 的实机证据。[环境实现](../../../src/Core/LoomCore/ShellEnvironment.swift) · [回归测试](../../../src/Core/Tests/ShellEnvironmentTests.swift)
- **双网关。** 使用合成凭据、两个回环服务和真实 Claude binary。默认策略命中临时用户 settings 的正确服务，模拟宿主端点请求数为零。显式终端模式使用本次导出的端点和 key，模型拒绝时 doctor 分别返回协议成功、模型失败。此测试不代表真实远端推理，真实回合见上表。[可复跑验证](../../../scripts/p0-provider-check.py)
- **交付边界。** CLI `--terminal-env` 仅对本条命令明确选择当前环境的允许字段；测试模型命令需指定一个 Agent。Claude 自定义端点缺少同一来源的认证信息时报告配置问题。App 预览通过 Launch Services 启动，开发 profile 与普通用户资料隔离。macOS 14 仍为部署目标，本轮未作最低版本实机、Developer ID 签名、公证或远端发布验收。

最终 Release 构建的 CLI 摘要前缀为 `503a7cf3`。一次中间构建的桌面复测中，OpenCode Research 超过原 UI 用例的 165 秒等待上限，测试中止时运行仍在进行。桌面用例已按实际回合超时等待，并在切换会话后逐一检查持久终态；最终产物的 12 格均通过。真实模型探测按钮的确认流程另用原生 UI + 测试协议进程验证。

## 10. P1 实施与验收

P0 基线提交为 `affecf7`。P1 的所有者是当前宿主内的 Store。Codex / Claude 成功回合结束后把进程归还到会话池（最多 12 个空闲会话，五分钟回收）；已提交的上轮 ID、原生句柄和有效配置必须匹配才能复用。Codex 有用户 MCP 配置时，初次隔离检查可能额外启动一个短命探测进程；三轮复用指完成问答的执行进程。OpenCode 保留原有独立服务。退出宿主后继续运行属于 P2。[会话运行时](../../../src/Core/LoomCore/Runtime.swift) · [异步管道与背压](../../../src/Core/LoomCore/PipeInbox.swift)

本机 Codex 接受 on-request 策略，回合可写时仅为当前 thread 和 turn 的命令／文件改动请求返回单次决策。Claude Code 2.1.333 实测还需要指定 stdio permission prompt tool 才会将写入请求交给宿主。审批采用不可变身份，拒绝过大或不可显示的预览；正常操作通过 journal 记录 requested、decided、deliveryUnknown、delivered，最后一项表示已写入管道。已撤回或过期的请求不能授权；崩溃后保留结果未知的记录。[协议路由](../../../src/Core/LoomCore/Adapters.swift) · [审批及审计](../../../src/Core/LoomCore/Permissions.swift)

| 验收 | 证据 |
|---|---|
| Codex 0.172.0 | 真实三轮问答 37 → 38 → 39 复用同一执行进程。前台终端对临时项目中的 `/bin/pwd` 请求分别拒绝和允许，两轮均收到终态及对应的投递记录。 |
| Claude Code 2.1.333 | 真实三轮问答复用同一执行进程；真实 Write 拒绝后测试文件不存在，仅允许一次后文件内容为 `verified`。有一次模型自行选择了不同的测试内容，验收程序按设计拒绝；固定工具输入后通过。 |
| OpenCode 2.4.3 | 原有真实三轮 Chat、停止后再发、Research、引用及追问通过。能力字段为 per-turn / turn-only。 |
| UI、CLI 与恢复 | 原生窗口依次拒绝、允许同一会话的不同请求；前台 PTY 允许／拒绝，JSON 输入与只读请求默认拒绝。离线双宿主、权限切换、失效线程、取消保留尾部、超时及宿主强退回收继续回归。 |
| 状态与资源 | 并发相反答复只有一次成功；同答复幂等；审批到期、撤回、旧 attempt、管道发送出错及孤主恢复有测试。stdout 背压时 stderr 仍可排空。单测加 [P1 验收脚本](../../../scripts/p1-acceptance.py) 可复跑。 |

本阶段只允许发起该运行的 App 或前台 CLI 作答。跨客户端 `loom permit`、常驻 daemon 和关闭 App 后接管活动回合仍按 P2 实施。

## 11. P2 实施与验收

P1 基线为 `14a6faa`。SwiftPM 和 Xcode 都生成 `loomd`。App 与 CLI 的项目、设置、诊断、会话、报告和引用操作都经本地协议。每个资料目录的实例锁保护启动和导入，socket 为 0600，双方核对有效 UID。握手协商主版本和帧大小后才允许访问方法。开发时可前台启动；安装版使用随包 LaunchAgent。见 [daemon](../../../src/Core/LoomCore/DaemonHost.swift)、[连接与注册](../../../src/Core/LoomCore/DaemonWire.swift) 和 [profile 切换](../../../src/Core/LoomCore/DaemonProfile.swift)。

**第 5 节订阅设计的实施取舍。** `run.subscribe` 使用有游标的有界长轮询。服务在同一条件锁下读取已提交页或等待变更，每次最多返回 64 条；慢读者的 socket 写入在锁外进行。客户端提交游标前按 seq 校验，断线后从最后已处理的序号补读。持久日志保留新增回合的完整事件，导入历史从 seq 1 的快照开始。变更请求使用独立 request ID，在同一事务中保存回执和资源。一次重试创建新的 run ID，停止绑定具体 run。实现见 [客户端](../../../src/Core/LoomCore/DaemonClient.swift)、[事件日志](../../../src/Core/LoomCore/RunJournal.swift) 和 [窗口](../../../src/macOS/App/Workspace.swift)。

| 场景 | 实测结果 |
|---|---|
| 冷启动与协议 | 八个独立 CLI 同时冷启动得到同一 PID。第二个资料目录使用另一实例。未握手的写入及不兼容主版本均被拒绝。 |
| 窗口、CLI 与审批 | 实际 SwiftUI 窗口发送可写 Chat，出现审批后退出。独立 CLI 对同一 run 允许一次、接收 `approved` 和终态，重开窗口读回答案。另一组用例验证相反审批只有一次成功；停用 Agent 阻止新回合，旧回合仍可完成。 |
| 故障注入 | SQLite 在回合创建事务中报错时，回合、事件和回执一起回滚。写完正文、广播前强退后，重连读到原正文和唯一一次 interrupted。丢失创建回执再发只创建一个资源；审批写入 agent 管道并记录 delivered 后强退，恢复后没有再次投递。 |
| 资料迁移与回退 | 用 P1 原提交重新构建旧 CLI，分别以隔离的默认 Application Support 路径及显式资料目录演练。P2 能读取旧报告、引用和创建请求键，追问后旧 CLI 仍读到原报告。另测未释放的旧租约阻止切换、已提交 WAL 纳入备份、新旧两侧可分别新增记录。 |
| 真实 Agent | Apple Silicon / macOS 27.2.1 上，Codex、Claude Code、OpenCode 分别完成三轮 Chat、取消后再次发送、项目 Research、源码引用及追问；测试项目未出现要求尝试写入的文件。Codex 使用 `gpt-6.2-sol`，Claude 使用本机默认模型，OpenCode 使用 `opencode/deepseek-v4.1-flash-free`。 |
| 打包与系统边界 | Xcode 的 Debug / Release 原生构建包含 `Contents/Library/LaunchServices/loomd` 和 `Contents/Library/LaunchAgents/com.naijoug.loom.loomd.plist`。Service Management 对 enabled、requiresApproval、notFound 和首次注册有状态测试。用户真实登录项授权、Developer ID 签名公证及 macOS 14 实机仍待验收。 |

重跑用例见 [P2 故障及跨入口脚本](../../../scripts/p2-acceptance.py)、[迁移和注册测试](../../../src/Core/Tests/DaemonProfileTests.swift) 与 [原生窗口用例](../../../src/macOS/UITests/WorkspaceTests.swift)。README 的构建命令、会话持有者、非交互审批和资料目录均已按 P2 更新。P1 的第 10 节保留为该提交的历史验收记录。

## 12. P3 原生终端与验收

2026-12-03，在 Apple Silicon、macOS 27.2.1 上验证了 P2 工作树之上的 P3。侧栏「终端」打开独立 SwiftUI 窗口，复用设置页已启用的 Agent。可以启动原生 TUI，或直接进入其登录命令。AppKit 视图负责键盘、中文输入法组合、尺寸变化及绘制。使用固定版本 SwiftTerm 1.10.1，当前构建路径可直接使用仓库原有 Xcode 工具链。见[终端窗口](../../../src/macOS/App/TerminalWindow.swift)和[组合输入实现](../../../src/macOS/App/NativeTerminalView.swift)。

| 场景 | 行为和验证 |
|---|---|
| PTY 与接续 | daemon 持有主端，监督进程建立控制终端并管理前台进程组。实测关闭窗口再重开，仍能向原 PID 输入；显式结束和 daemon 强退均能回收测试进程。终端端点通过握手能力声明，旧 daemon 会返回升级提示。 |
| 输出与输入 | 每个实例保留最近约 512 KiB 的输出，分块裁剪，多保留的部分最多 64 KiB。按字节偏移读取；越过缓存或尺寸边界时由后台模拟器生成当前可见文本屏幕。断开期间设备查询仍有应答。测试覆盖中文 UTF-8、AppKit 组合候选与提交、103×33 尺寸、旧窗口输入被拒绝、重复投递去重及结束前的最后一行。隐藏输入在 PTY 关回显时未出现在回放和资料库中。 |
| 状态与钩子 | 根 OSC 7501 状态优先，缺少报告时显示未知。可按 profile 启用 Claude 的 UserPromptSubmit、PermissionRequest、Stop 三个状态通知，仅注入新交互终端的启动参数。卸载立即撤销活动终端的钩子标识。钩子通过短生命周期 helper 向原有 socket 上报，并校验终端 ID、运行 ID、随机标识。真实 Claude Code 的 print 模式连接本地 Messages 测试服务，触发 UserPromptSubmit 与 Stop，界面状态数据分别收到 working 和 done。fixture 另验证卸载、错误归属和等待状态不产生结构化审批。 |
| 实际 Agent | Codex 0.172.0 与 Claude Code 2.1.333 在隔离配置目录打开真实 TUI，断开、接续、调整窗口并结束。Codex 交互模式使用 `--no-daemon`。OpenCode 2.4.3 使用独立服务进入真实登录提供商选择界面，键盘导航后退出。此项验证到登录界面交互，未提交个人凭据或完成第三方 OAuth。 |
| 会话边界 | 同时保留至多 16 个终端。关闭窗口释放输入控制；意外失联的活动窗口会在心跳超时后释放。历史字节只保存在该 daemon 的内存中。SQLite 记录启动、断开时间与进程退出结果。重启 daemon 后，遗留活动记录标记为 interrupted。 |

离线验收使用 `python3 scripts/p3-acceptance.py <loom>`，加 `--login` 使用本机已安装的 Agent 验证交互入口。AppKit 输入与两次打开窗口后的端到端输入测试纳入 Loom scheme。见[验收脚本](../../../scripts/p3-acceptance.py)、[窗口测试](../../../src/macOS/UITests/TerminalTests.swift)与[PTY 实现](../../../src/Core/LoomCore/TerminalSession.swift)。

## 13. P4 ACP 注册、适配与验收

2026-12-03，在 P3 工作树上接入 ACP v1 stdio。设置页会列出在本机发现的候选启动器；用户选择后才启动程序握手。自定义启动器支持命令名、独立参数及文件选择器。资料库按 `acp.<标识>` 保存启动器和协商能力，原来的三个 Agent ID 继续用于已有会话。发现、协议连通和真实模型响应分别验证。见[适配器](../../../src/Core/LoomCore/ACP.swift)和[注册表](../../../src/Core/LoomCore/ACPRegistry.swift)。

- **会话。** Agent 支持时优先使用 `session/resume`，其次采用 `session/load` 并忽略协议回放的旧正文。其余情况根据本地历史重建上下文。通用 Agent 可复用兼容的活动进程。模型列表和选择读取会话实际公布的选项，指定的模型无法确认时，在提交 prompt 前报错。已发送 prompt 后断线保留中断状态。
- **权限。** 客户端没有向 ACP 程序开放宿主文件写入或终端命令接口。可审阅的单次请求接入现有审批面板和 CLI。未知、过期、仅含永久选项或缺少操作细节的请求会被拒绝或取消。通用 ACP 程序也可能自带本机工具，因此目前只在用户明确授权的 Chat 回合启用。Research 继续使用有工具约束的适配器。
- **OpenCode 切换。** 2.4.3 的 `acp` 子命令自行启动独立服务，显式追加 `--standalone` 会报参数错误。每回合先通过 `debug agents --standalone` 校验相同配置下的有效权限，再通过 ACP 的模式选项确认 `loom-local`。只读回合允许 read/glob/grep，可写回合的 edit 使用 ask。当前默认 ACP；切回 run 的入口在设置页 OpenCode 菜单和 `loom agent backend opencode run`。切换时保留 Loom 历史并重新建立原生上下文。[OpenCode 命令源码](https://github.com/anomalyco/opencode/blob/v2.4.3/packages/cli-rs/crates/cli/src/commands/acp.rs)

| 验收 | 结果 |
|---|---|
| 真实 OpenCode 2.4.3 | 同一测试脚本、模型 `opencode/deepseek-v4.1-flash-free` 和隔离项目，run、ACP 两条路径均通过 37 → 38 → 39、取消后再发、Research 报告、引用定位和追问。只读项目没有写入标记。ACP 的真实编辑请求分别拒绝和允许后，临时文件分别保留 old 和变为 new。此版本在拒绝后可把回合结束为 cancelled。 |
| 第二个真实 ACP Agent | 本机 GitHub Copilot 1.0.117 以 `copilot --acp --stdio` 注册，协议握手成功。真实 Chat 两轮返回 37、39，第二轮复用同一执行 PID。 |
| 协议与权限反例 | 离线 peer 覆盖不兼容版本、注册 ID 冲突、分组模型选择、会话重载与回放隔离、缺少原生续聊能力、失效会话与认证失败的不同处理、跨会话审批、撤回、单次允许/拒绝、停止尾部文本、断线零重发，以及未确认只读配置时零 prompt。 |
| 原生界面 | 自动发现候选、注册并启用、授权后发送 Chat、收到正文均由 XCTest 驱动。另有 CLI 路径覆盖 Research 的能力筛选、协议回退和资料重开。 |

[离线及真实验收入口](../../../scripts/p4-acceptance.py) · [ACP 窗口用例](../../../src/macOS/UITests/ACPTests.swift) · [协议初始化](https://agentclientprotocol.com/protocol/v1/initialization) · [会话配置选项](https://agentclientprotocol.com/protocol/v1/session-config-options)

P0–P4 的开发阶段已实施。发行签名和公证、安装版系统登录项的真实用户批准、macOS 14 实机验证仍按第 11 节单列。
