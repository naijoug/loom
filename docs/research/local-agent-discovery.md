# Loom 本机 Agent：三份源码对照与 Swift 原生方案

2026-12-02。针对用户已经能在终端使用 Codex、Claude Code 或 OpenCode，却在桌面被要求配置路径的问题。下文引用公开仓库的固定提交。产品文档用于核对用户体验，技术结论取自对应实现。

2026-12-14 增补的独立产品笔记覆盖 [Herdr Core](ade/herdr-core.md)、[Orca](ade/orca.md) 和 [Paseo](ade/paseo.md)。本文保留本机发现专题与历史验收记录。

## 用户应该看到什么

打开 Loom 时，Chat 的 Agent 菜单列出已发现、已启用的工具。设置页只有名称、检测状态和一个即时生效的开关。模型继承该 CLI 的默认值，覆盖模型和连接诊断放在次级菜单。常规流程需要输入的第一段文字应当是用户的问题。自动检测遗漏非标准安装时，可以通过系统文件选择器指定程序。

Loom 要分别回答三个问题：机器上有没有这个程序、Loom 能否与它通信、当前账号能否使用选定模型。找到程序即可进入选择器；协议诊断验证第二项；真实请求才能验证第三项。例如本机 OpenCode 的诊断成功后，某模型来源仍拒绝推理，而另一个已配置模型成功读到项目中的数值 37。设置页应该指出需要处理的是模型来源，避免引导用户反复查找已经安装的程序。

## 三个项目实际上怎么做

| 项目 | 源码与产品行为 | 对 Loom 有直接价值的做法 |
|---|---|---|
| Herdr App / herdr-core | Rust holder 持有 PTY、派生程序及其输出，保留每个终端有限的尾部缓冲；状态模块解析进程主动发出的 OSC 7501，区分工作、等待用户和结束。Unix core 在特定启动场景通过非交互登录 shell 捕获环境，使用输出边界标记处理 shell 自身的输出。App 的活动 Agent 列表与机器上安装了哪些 CLI 是两种不同的数据。 | 不要求每种 CLI 都提供同一种模型 API 才能作为终端程序运行。如果做通用终端，保留其原生登录、交互和状态；将“可启动的工具”与“正在运行的会话”分别展示。[官方说明](https://herdr.dev/) · [PTY holder](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/holder.rs) · [状态协议](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/status.rs) · [登录环境采集](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/platform/unix_login.rs) |
| Orca | 安装检测维护已知命令和依赖，支持禁用和高级命令覆盖。检测入口可先补齐 shell PATH，再批量检查目标主机；PATH 漏掉的命令才查已知安装目录，也识别 Orca 管理的安装。终端运行和结构化 Chat 有独立适配，例如源码中有 Codex app-server 和 OpenCode ACP 连接。 | 最合适的设置交互参考：普通用户选择产品名称。发现命令、核实依赖、处理 Finder 的不完整 PATH 和选择协议都归宿主管理。[安装检测](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/preflight/installed-agent-detection.ts) · [补齐 PATH](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/ipc/command-path/agent-detection-shell-path.ts) · [主机查找](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/preflight/agent-command-detection.ts) · [OpenCode ACP](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/opencode/acp/opencode-acp-connection.ts) |
| Paseo | 桌面启动本机 daemon；Provider 注册表封装会话、能力和模型目录。Unix 程序解析在 PATH 候选中查找，可按需做限时版本探测。桌面登录环境解析有输出标记、超时与备用启动方式。Claude 实现引入官方 Agent SDK，Codex 连接 app-server；核实的 OpenCode 路径可启动独立的本地 HTTP 服务并消费事件。 | Swift 中也应按 Agent 能力统一上层接口，允许适配器选择不同传输。用户停用、安装状态、模型目录刷新和模型调用失败分别处理。把手工命令覆盖留给特殊情况。[官方文档](https://paseo.sh/docs) · [程序解析](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/executable-resolution/executable-resolution.ts) · [环境解析](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/desktop/src/login-shell-env.ts) · [Provider 注册表](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/server/agent/provider-registry.ts) · [Claude SDK](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/server/agent/providers/claude/query.ts) · [OpenCode server](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/server/agent/providers/opencode/server-manager.ts) |

## Swift 原生落地

**第一步，可试用的交互。** SwiftUI 的原生 Settings 场景通过侧栏和 ⌘, 进入。LoomCore 统一解析路径，覆盖进程 PATH、Homebrew、用户 bin、OpenCode 安装目录及常见 Node 管理器；SQLite 保存启用偏好、可选模型和非标准安装的选择。App、CLI 和旧会话发送前共用这些配置。当前工作树已实现这部分，新增真实 OpenCode 2.x 结构化调用。手动选过程序会保留该选择，自动检测得到的路径则属于可重新计算的数据。

**第二步，补齐 Finder 与终端的一致性。** 建议在 LoomCore 中增加一个 Swift actor，异步解析用户真实 shell 的搜索路径。先显示现有快速探测结果；后台以账户登记的 shell、固定参数和受控工作目录取回由随机标记包裹的 PATH。zsh / bash / fish 分别验证；遇到只在交互配置中加载的版本管理器，再做有时间预算的交互登录探测。总超时、字节上限、失败回退和缓存由该 actor 管理。按目录顺序检查普通可执行文件，同时保留该 PATH 供 shebang 查找 node。CLI 可直接使用其有效终端环境。对自定义别名和函数仅报告诊断，不把它们当作任意 shell 命令执行。启动来源、选中程序和版本可用于诊断，应将启动环境来源作为明确的内部字段。尤其是从另一个 Agent 的终端启动 Loom 时，不能把该宿主的临时 token、网关或嵌套运行标志默认当成用户登录环境。对 Claude 应先验证受支持的用户配置加载方式，以及认证变量和端点是否成套，再决定哪些继承值可传递。对 Research 保留经反例验证的只读工具策略。环境、端点凭据与原始 stderr 均不作为诊断内容落盘。

**第三步，统一会话而保留协议差异。** SwiftUI 只消费开始、正文增量、工具活动、待授权、结束等事件。Codex 用 app-server，Claude Code 用双向 stream-json。OpenCode 当前验证的是独立 run 进程及其 JSON 事件；若需要可交互审批或特性较完整的流，建议对比 Orca 的 ACP、Paseo 的 HTTP 服务两条实现，先做小型 ACP 原型。在新建、续聊、模型切换、停止及只读写入反例通过后，再更换现有适配器。（后续已实现 OpenCode ACP 后端与通用 ACP，见[运行时 · Agent 适配器](../architecture/runtime.md#agent-适配器)。）通用 ACP 只有通过当次能力与权限验证后才能用于只读 Research；仅支持 TUI 的工具可以在终端中运行。Research 的报告和引用校验仍由 LoomCore 管理。

**第四步，按后台运行需求引入 loomd。** 如果要求关掉 App 后正在执行的回合继续运行，并且 CLI 能从中途接入，建议由本机 Swift helper 持有进程，App 和 CLI 经用户私有 Unix socket 连接。事件带 run ID 和递增序号，SQLite 保存提交位置；重新连入时先补读，再订阅新增事件。原生 provider session ID 用于下一轮对话，不能证明上一个进程仍然活着。daemon 重启应把无法确认的运行标为中断，避免重复执行。PTY 由后续独立功能承接交互式登录和无结构化协议的程序，不从终端屏幕反推可靠的报告或审计记录。（后续已实现 loomd 与终端页，见[运行时](../architecture/runtime.md)。）

| 验收 | 预期结果 |
|---|---|
| Finder 冷启动；终端 PATH；仅登录 shell 可见的安装；shell 启动脚本卡住 | 前两项能直接使用；第三项经后台补查出现；最后一项按预算回退，窗口可继续操作。登录 shell 补查已在后续 P0 实现。 |
| 已安装 / 未安装 / 停用 / 网关拒绝 | 给出不同状态；开关立即保存并跨重启生效；账号错误明确指向模型或认证。 |
| 跨入口操作 | 在 App 启用后终端可用，停用后原会话仍可读；未开始的回合不调用停用的 Agent。 |
| 结构化与终端能力 | 每种结构化适配器实测首问、续聊、取消、引用和只读限制；终端型 Agent 的可用性独立呈现。 |
| 将来启用 daemon | 关闭窗口后能按序补读同一运行；主机重启不会重做已经执行的工具调用。 |

与现有 [运行时计划](../plans/2026-12-02/18:39-swift-agent-runtime.md) 配套阅读。该计划将常驻持有者、交互审批、PTY 和 ACP 列为后续工作。本次源码核对补充了两个边界：Herdr App 与旧 Herdr TUI 使用不同服务；Paseo 此版本的 OpenCode 适配器有专门的 HTTP 服务实现。Loom 选择 ACP 属于产品设计决策，应由能力和验收结果决定。

## 本轮验证边界

免填路径的原生窗口用例已通过：从 PATH 自动找到 Claude Code 协议测试程序，仅点击开关，重启 App 后从 Research 成功发送。6 个核心单测及最终离线桌面套件通过；真实 OpenCode 2.4.3 以本机已配置模型完成三轮 Chat、中止后续发、只读 Research、引用读取及追问。调试过程中有两次 OpenCode 权限预检未获确认，均在模型调用前中止；最终 Release 的完整回归通过。此处为该次调研时的验收基线。登录 shell 补查与跨宿主认证隔离已在后续 P0 完成，见[运行时计划第 9 节](../plans/2026-12-02/18:39-swift-agent-runtime.md)。写作时 daemon、PTY 和通用 ACP 尚属后续阶段，现已实现 loomd、终端页 PTY 和通用 ACP，见[运行时](../architecture/runtime.md)。

---

2026-12-12 补查沿用上表三个固定提交。Herdr 只核公开的 herdr-core。以下验收用例供 Loom 设计时使用。

## Herdr 的终端接续与程序丢失

用户可以后台启动程序、只读查看末尾输出或附着接管。离开查看器不结束程序。使用 keep 的终端在原程序丢失后恢复到新 shell，旧任务不会自动重跑。

herdr-core 的 holder 是程序父进程，持续读取 PTY，按终端保留约 1 MB 尾部供 core 重建画面。程序状态来自 OSC 7501 上报，文档还允许把旧屏幕放在新 shell 上方。旧屏幕中的成功提示不能证明当前进程完成。

**Loom 验收建议**　分别关闭查看器、重启控制服务和终止被托管的程序。界面要区分重新附着、仅有历史和需要重新启动，并明确标记历史分隔线。

文档与实现　[README.md L48](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/README.md#L48) · [holder.rs L1](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/holder.rs#L1) · [status.rs L1](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/status.rs#L1)

[检索该产品的文档](sources.html#x01) · [官方入口](https://herdr.dev) · [按功能对照](README.md)

## Orca 如何在目标主机确认 Agent 可用

用户在终端已经装好 CLI，桌面应用可能拿不到相同环境。Orca 允许覆盖命令，在目标主机合并探测正常命令与覆盖路径，还能识别宿主管理的安装。

检测入口可以先补齐 shell PATH。探测列表经过去重，覆盖命令还需满足依赖集合。宿主管理的副本只在本机上下文合并，避免把它误报为 WSL 客体里的可执行工具。

**Loom 验收建议**　同一工具在桌面可用、远端未安装时，分别显示各自结果。发现成功后继续分开验证协议、登录和模型可用性。

文档与实现　[README.md](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/README.md) · [installed-agent-detection.ts L103](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/preflight/installed-agent-detection.ts#L103) · [agent-command-detection.ts](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/preflight/agent-command-detection.ts)

[检索该产品的文档](sources.html#x02) · [官方入口](https://orca.dev/docs) · [按功能对照](README.md)

## Paseo 如何把同一个终端搬到另一块屏幕

用户从另一台设备打开工作区时，既需要 Agent 的结构化会话，也需要终端当前画面。Provider 注册表分别接入 Claude、Codex app-server、通用 ACP 与 OpenCode 等实现。

终端回放单独使用 begin、data、end 三段。开始帧带行列数、保留历史行数、修订号及前导数据，正文按 64 KiB 分块。客户端据此可以先恢复终端尺寸，再绘制内容。终端字节流本身不能代替可回答的审批事件。

**Loom 验收建议**　小屏重连长输出时，先应用尺寸再回放。断在半途时识别未结束的快照，恢复后核对实时输出没有重复混入历史。

文档与实现　[README.md](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/README.md) · [provider-registry.ts](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/server/agent/provider-registry.ts) · [terminal-replay.ts L12](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/terminal/terminal-replay.ts#L12)

[检索该产品的文档](sources.html#x03) · [官方入口](https://paseo.sh/docs) · [按功能对照](README.md)
