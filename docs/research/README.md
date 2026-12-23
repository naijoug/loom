# Loom 产品调研导读

2026-12-23 更新。**[按产品阅读功能与架构](products.md)** · [按主题检索官方资料](sources.html) · [按场景找源码](#按场景找源码)

每篇笔记先按功能说明用户入口、操作结果、限制和模块分工，再保留具体案例与 Loom 验收建议。调研覆盖 61 个 Agent 产品和 15 个研究工具，统计口径和未取得正文的项目见[资料缺口](products.md#资料缺口)。

| 想查什么 | 产品范围 | 功能矩阵 |
|---|---|---|
| 工作台怎样管理多个 Agent、终端与代码变更 | [19 个 ADE](ade-products.md) | [工作区、通信、评审与并行任务](ade-feature-report.md) |
| 运行时怎样执行工具、控制回合与保存上下文 | [19 个 Harness](harness-products.md) | [协议、权限、模型和扩展](harness-feature-report.md) |
| 长期运行、主动任务、记忆和多端使用 | [22 个个人 Agent](personal-agent-products.md) | [渠道、记忆、任务和配对](personal-agent-feature-report.md) |
| 从提问、计划到读报告、复用资料 | 15 个研究工具 | [计划、来源、引用与对照数据](research-tools-report.md) |
| 桌面端如何接入已经安装的 CLI | [Orca、Herdr、Paseo](local-agent-discovery.md) | [Orca](ade/orca.md)、[Herdr Core](ade/herdr-core.md)、[Paseo](ade/paseo.md) |

四个主题都有资料库文件（`*.library.json`，[格式](research-tools-report.md#5-资料库格式)）：产品、标签、功能和每个产品的做法。在 Loom 的“资料库”中按产品或功能浏览，或运行 `loom library list`。

[打开可搜索的官方资料目录](sources.html)。在本地浏览器打开此 HTML 即可检索，无需运行服务。可以按正文主题、产品、资料来源和引用范围过滤，也可以输入多个路径关键词。主题由程序匹配，具体行为请回笔记核对。正文与代码在原站打开。GitHub 文件预览会显示 HTML 源文件，可下载后用浏览器打开。

## 从一次改代码的任务看架构

假设用户让 Agent 修改一处代码，执行中补充一句“先别改配置”，然后离开电脑。回来时需要确认改了什么、还有哪些动作等人批准，以及哪些改动能撤回。沿着这条流程，可以把工作台、Agent 和持久化各自负责的状态分清。

| 用户看到的变化 | 需要记录的事实 | Loom 中可先查看的位置 | 可比较的实现 |
|---|---|---|---|
| 选择 Agent，点击发送 | 可执行程序、启动位置、实际权限、所用模型、原生会话标识 | [Shell 环境](../../src/Core/LoomCore/Agents/ShellEnvironment.swift)、[权限能力](../../src/Core/LoomCore/Models/AccessMode.swift)、[适配器](../../src/Core/LoomCore/Agents/AgentCall.swift) | Orca 的主机探测与 OpenHands 的执行环境认证 |
| 执行中补充要求 | 消息被宿主接收、运行时接收、真正生效是三个时间点 | [下一轮队列](../../src/Core/LoomCore/Runtime/TurnQueue.swift)、[运行服务](../../src/Core/LoomCore/Runtime/Service.swift)、[ACP](../../src/Core/LoomCore/Agents/ACP.swift) | T3 Code 的多条排序、Vibe Kanban 的单条替换、OpenClaw 的工具边界 |
| 等待人工决定 | 发起回合与尝试、请求 ID、由谁答复、是否已过期、工具是否执行 | [审批请求与答复](../../src/Core/LoomCore/Runtime/Permissions.swift)、[工具事件](../../src/Core/LoomCore/Timeline/ToolEvent.swift) | HumanLayer 的剩余待决计数和 Nod 的执行结果 |
| 重新打开窗口 | 已保存的消息、最后事件序号、原生进程是否存活、模型上下文能否续接 | [回合快照](../../src/Core/LoomCore/Timeline/TurnSnapshot.swift)、[事件分页](../../src/Core/LoomCore/Storage/RunJournal.swift)、[客户端](../../src/Core/LoomCore/Timeline/TimelineClient.swift) | Warp 的会话恢复与 Paseo 的终端画面回放 |
| 查看改动、撤销或分叉 | 对话边界、文件基准、工作树、外部操作结果，以及回退后仍保留什么 | [会话存储](../../src/Core/LoomCore/Storage/Store.swift)、[回合记录](../../src/Core/LoomCore/Runtime/TurnAttempt.swift) | Codex 的对话前缀、OpenCode 的暂存撤销、Morph Code 的独立对象库 |

以上位置是阅读 Loom 现有代码的入口。下文涉及的新增交互和验收标准是设计建议，未列入发布计划。

### 决策一　用户在运行中又发了一条消息

| 产品 | 何时消费 | 用户需要知道的限制 |
|---|---|---|
| [Vibe Kanban](ade/005-vibe-kanban.md) | 当前执行结束后取会话待发项 | 一个内存位置，新内容会替换旧内容 |
| [T3 Code](ade/001-t3code.md) | 用户选择下一轮或本轮引导 | 用户排序与系统通知、子任务完成分开处理 |
| [OpenClaw](harness/001-openclaw.md) | 运行时到达可接收边界 | 并行发出的工具可能全部执行。停止等待后，后台命令也可能还在运行 |
| [pi](harness/005-pi.md) | 返回投递结果，后续工作通过事件报告 | 一次底层运行结束后还可能接续，客户端要看最终空闲事件 |
| [Codex](harness/004-codex.md) | 当前回合有引导入口，原生队列另需实验能力 | 只实现了基础握手的客户端不能假定有原生队列 |

**建议先实现可撤回的下一轮消息。** 由 loomd 保存待发内容与唯一 ID，只有确认运行时接收后才移出待发区。原生队列和本地队列选一个负责投递。回执丢失时先查询或显示“待核实”，盲目重试可能重复执行。支持引导时增加单独入口，并说明已启动的操作仍可能完成。

**Loom 现状（2026-12-13）**　已实现 loomd 本地的下一轮队列，见[运行时 · 下一轮排队](../architecture/runtime.md#下一轮排队)。待发项带唯一 ID 和请求编号，与回合记录在同一受理事务中移出队列。之后运行时失败按普通失败回合处理，可重试。只有上一回合正常完成才自动投递。停止、失败、配置失效或 loomd 重启时暂停队列，等待用户确认。“全部授权”不入库，自动降级为“问我”。尚未接入 Codex 原生队列与回合中引导（steer）。

### 决策二　用户要回到上一个版本

| 操作意图 | 对话会怎样 | 文件会怎样 | 首选参考 |
|---|---|---|---|
| 保留原方案，再试一条路 | 新建原生会话并保留分叉点 | 默认仍需确认是否共享目录 | [CloudCLI](ade/012-cloudcli.md)、[Paradev](ade/008-paradev.md) |
| 删除失败对话 | 截掉选中回合及之后的历史 | Codex 的该方法不改变文件 | [Codex](harness/004-codex.md) |
| 保留讨论、还原代码 | 保留原聊天 | 预览受影响路径，选择只恢复代码 | [Gemini CLI](harness/006-gemini-cli.md)、[Cline](harness/008-cline.md) |
| 修改较早的需求再提交 | 先暂存撤销，可清除 | 预览阶段可能已写回文件 | [OpenCode](harness/003-opencode.md) |
| 没有原生文件快照 | 宿主保留对话和快照的对应关系 | 私有对象库需要披露忽略项与用户后改的文件 | [Morph Code](ade/018-morph-code.md)、[opcode](ade/007-opcode.md) |

**验收重点**　准备一个有暂存改动的项目，让 Agent 新建文件，再由用户手改一处。依次试只撤销对话、预览文件、取消预览、恢复中断。每一步都核对原暂存区、用户手改内容、未跟踪文件和当前会话 ID。已经推送的提交、发出的通知等外部结果需要单独说明。

### 决策三　多个窗口都能操作时，谁说了算

- **审批。** [Loom 的 PermissionBroker](../../src/Core/LoomCore/Runtime/Permissions.swift) 已区分重复答复、冲突、过期和写入失败。可以把这些结果直接呈现在旧卡片上。用 [HumanLayer](ade/014-humanlayer.md) 的多请求案例检验会话何时离开等待状态，再用 [QwenPaw](personal-agent/006-qwenpaw.md) 的身份边界检验谁能答复。
- **恢复。** [Herdr](local-agent-discovery.md) 保留的终端尾部、[Warp](ade/002-warp.md) 恢复的原生会话和 Loom 保存的回合快照分别回答“之前看见什么”“模型还记得什么”“宿主记录了什么”。断线重连先恢复只读视图，确认原生会话后再开放继续执行。
- **远程。** 如果将来支持手机，比较 [PhoneClaw](personal-agent/022-phoneclaw.md) 的显式选机与 [Moltis](personal-agent/020-moltis.md) 的设备撤销。通知跳转要定位到原任务。过期卡片不能因为手机保留了旧界面就重新生效。
- **长期信息。** [nanobot](personal-agent/003-nanobot.md) 先归档再整理，[Hermes](personal-agent/002-hermes-agent.md) 在写入前重新核对用户确认过的目标。若 Loom 只需要跨回合接续，可先提供可查看的项目摘要，另行决定哪些事实值得跨项目保留。

## 按场景找源码

每个案例都链接到对应笔记。右栏直达本次选读的一个实现位置，笔记中另有官方说明、其他模块和具体测试场景。编号仅在原分类内有效。

### 发送、排队与自动接续

| 产品 | 重点问题 | 实现入口 |
|---|---|---|
| [T3 Code](ade/001-t3code.md) | 排队时还能调整什么 | [QueuedRunOrder.ts L8](https://github.com/pingdotgg/t3code/blob/6a21e503f1a9edd6758e1501f03cec0b69299cef/apps/server/src/orchestration-v2/QueuedRunOrder.ts#L8) |
| [Vibe Kanban](ade/005-vibe-kanban.md) | 追问会覆盖还是累积 | [queue.rs L22](https://github.com/BloopAI/vibe-kanban/blob/09576b3e6589abe3ee11d090fc1abd506bc39272/crates/server/src/routes/sessions/queue.rs#L22) |
| [OpenClaw（运行时）](harness/001-openclaw.md) | 纠正指令到达时，哪些动作已经无法撤回 | [agent-loop-steering.ts L43](https://github.com/openclaw/openclaw/blob/b87ff5603192ed2656ba9da0a8dd3dd80c5a2d29/packages/agent-core/src/agent-loop-steering.ts#L43) |
| [pi](harness/005-pi.md) | 请求成功后，什么时候可以提示完成 | [rpc-mode.ts L437](https://github.com/earendil-works/pi/blob/2d39829e4ad0aaebe810b1fab7fe8aa6aa988058/packages/coding-agent/src/modes/rpc/rpc-mode.ts#L437) |
| [OmO（Oh My OpenAgent）](harness/009-oh-my-openagent.md) | 待办未完成时是否应该自动继续 | [idle-event.ts L28](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/omo-opencode/src/hooks/todo-continuation-enforcer/idle-event.ts#L28) |
| [mini-swe-agent](harness/018-mini-swe-agent.md) | 最小循环在哪里停下来 | [default.py L126](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/src/minisweagent/agents/default.py#L126) |
| [NanoClaw](personal-agent/009-nanoclaw.md) | 同一会话连续收到多次唤醒 | [reconcile-queue.ts L5](https://github.com/nanocoai/nanoclaw/blob/0a94186254c43887db465f2707d8401d42973860/src/reconcile-queue.ts#L5) |
| [Boop](personal-agent/021-boop.md) | 用临时 Codex 线程承接长期聊天 | [codex-app-server.ts L300](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/server/runtimes/codex-app-server.ts#L300) |

### 审批、权限与多端答复

| 产品 | 重点问题 | 实现入口 |
|---|---|---|
| [AionUi](ade/003-aionui.md) | “始终允许”的作用域 | [ApprovalStore.ts L37](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/packages/desktop/src/common/chat/approval/ApprovalStore.ts#L37) |
| [Happy](ade/006-happy.md) | 手机选的权限在 CLI 如何落地 | [types.ts L41](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/api/types.ts#L41) |
| [OpenChamber](ade/013-openchamber.md) | 草稿权限与运行中会话权限 | [permissionAutoAccept.ts L46](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/ui/src/components/chat/permissionAutoAccept.ts#L46) |
| [HumanLayer（CodeLayer / Riptide）](ade/014-humanlayer.md) | 最后一个审批完成后才恢复运行 | [resolve.effect.ts L67](https://github.com/humanlayer/humanlayer/blob/08f6748f390ce95281da36eb2e568ae04f55b09f/apps/riptide-api/src/orpc/api/approvals/resolve.effect.ts#L67) |
| [Ekko Studio](ade/015-ekko-studio.md) | 把 ACP 选项转成能安全点击的按钮 | [permission.ts L5](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/coding-agents/protocol/acp/permission.ts#L5) |
| [goose](harness/010-goose.md) | 一次模型请求包含多项工具时怎样授权 | [permission_inspector.rs L72](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/crates/goose/src/permission/permission_inspector.rs#L72) |
| [Qwen Code](harness/015-qwen-code.md) | 审批后继续原来的哪次调用 | [hosted-approval-continuation.ts L104](https://github.com/QwenLM/qwen-code/blob/f6db90d2ba0e6dfc12c80a14f0a6fbd63241bcaf/packages/cli/src/serve/hosted-approval-continuation.ts#L104) |
| [Crush](harness/016-crush.md) | 工具可见、默认放行与会话许可 | [permission.go L314](https://github.com/charmbracelet/crush/blob/262d1d998ec7d564e0999438b024f9e8a0b24619/internal/permission/permission.go#L314) |
| [Kilo Code](harness/017-kilocode.md) | 记住授权后如何查找和撤销 | [saved.ts L17](https://github.com/Kilo-Org/kilocode/blob/ab82cc1e44dedcca6280cf30f57e539e9ffa266b/packages/core/src/permission/saved.ts#L17) |
| [Kimi Code CLI](harness/019-kimi-code.md) | 审批历史里为什么要保留取消和错误 | [toolApprovalService.ts L41](https://github.com/MoonshotAI/kimi-code/blob/b2bed32848cd82257ab4142b8225a7ef4f5985e9/packages/agent-core-v2/src/agent/toolApproval/toolApprovalService.ts#L41) |
| [QwenPaw](personal-agent/006-qwenpaw.md) | 同一 Agent 下谁能代为确认 | [service.py L36](https://github.com/agentscope-ai/QwenPaw/blob/8095e16973e1a7bc49fceb90a09beda35488d585/src/qwenpaw/app/approvals/service.py#L36) |
| [ZeroClaw](personal-agent/008-zeroclaw.md) | 无人答复时流程怎样继续 | [timeout.rs L10](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/crates/zeroclaw-runtime/src/sop/approval/timeout.rs#L10) |
| [IronClaw](personal-agent/015-ironclaw.md) | 给模型看的工具结果怎样脱敏 | [credential_redaction.rs L1](https://github.com/nearai/ironclaw/blob/b0b999d96781516ee05e6ba961d6f3ead900da96/crates/contracts/ironclaw_host_api/src/credential_redaction.rs#L1) |
| [Brigade](personal-agent/016-brigade.md) | 手机发起的操作应在哪里审批 | [approval-router.ts L1](https://github.com/spinabot/brigade/blob/6aa84b6ba9c749951a2f6801f887bfdc1d86bdc8/src/agents/channels/approval-router.ts#L1) |
| [Nod](personal-agent/018-nod.md) | 用户同意和外部动作完成之间 | [approvals.ts L140](https://github.com/n8n-io/nod/blob/4740700850d6cd698ec4225dec09dbcb6337d65e/src/server/approvals.ts#L140) |
| [LobsterAI](personal-agent/019-lobsterai.md) | 同一张交互卡背后的不同答复路径 | [coworkPermissionIpc.ts L28](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/src/main/coworkPermissionIpc.ts#L28) |

### 恢复、撤销、分叉与工作树

| 产品 | 重点问题 | 实现入口 |
|---|---|---|
| [Warp](ade/002-warp.md) | 重新打开对话后，模型记得多少 | [resume.rs L9](https://github.com/warpdotdev/warp/blob/e66785261e56db054a56bdc265eb51831ff1ef0e/app/src/ai/agent_sdk/driver/harness/acp/resume.rs#L9) |
| [opcode（原 Claudia）](ade/007-opcode.md) | 从检查点恢复会删掉哪些文件 | [manager.rs L452](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/checkpoint/manager.rs#L452) |
| [Paradev（原 Superset）](ade/008-paradev.md) | 接管已有工作树 | [require-independent-worktree.ts L6](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/packages/host-service/src/trpc/router/workspace-creation/shared/require-independent-worktree.ts#L6) |
| [cc-haha](ade/010-cc-haha.md) | 离开隔离目录时保留什么 | [EnterWorktreeTool.ts](https://github.com/NanmiCoder/cc-haha/blob/da8fac8f36d1174343f177bdd45a9189cbd45ca4/src/tools/EnterWorktreeTool/EnterWorktreeTool.ts) |
| [CloudCLI（Claude Code UI）](ade/012-cloudcli.md) | 从指定消息分叉 Claude 会话 | [claude-fork.provider.ts L10](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/modules/providers/list/claude/claude-fork.provider.ts#L10) |
| [Claude Squad](ade/016-claude-squad.md) | 暂停工作树与终端意外消失 | [instance.go L509](https://github.com/smtg-ai/claude-squad/blob/070eb9387cda2be2e64aa1a32ee81be160c457a1/session/instance.go#L509) |
| [ThinkRail](ade/017-thinkrail.md) | 发现已有工作树并处理失效记录 | [worktreeRegistry.ts L10](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/workspaces/worktreeRegistry.ts#L10) |
| [Morph Code](ade/018-morph-code.md) | 按回合撤销和用户 Git 状态 | [checkpoint.go L1](https://github.com/anymorph-ai/morph-code/blob/6d2d60cf03a45b84ec2e1d7125d294fe21ac2659/morphcode/internal/checkpoint/checkpoint.go#L1) |
| [OpenCode](harness/003-opencode.md) | 撤销、反悔、正式改写的三个时刻 | [revert.ts L36](https://github.com/anomalyco/opencode/blob/c9b55845035db9bf6ce6bd8dafafb86107c7c9f2/packages/core/src/session/revert.ts#L36) |
| [Codex](harness/004-codex.md) | 对话回退与文件恢复分开设计 | [common.rs L695](https://github.com/openai/codex/blob/3ce49efb2151da65cd03d45b6ba46441b7edcfcd/codex-rs/app-server-protocol/src/protocol/common.rs#L695) |
| [Gemini CLI](harness/006-gemini-cli.md) | 只撤销文件，或只重写对话 | [rewindFileOps.ts L125](https://github.com/google-gemini/gemini-cli/blob/81ea1a3773fed80923b76216932029b870e5c81b/packages/cli/src/ui/utils/rewindFileOps.ts#L125) |
| [Cline](harness/008-cline.md) | 恢复检查点本身也可能失败 | [checkpoint-restore.ts L43](https://github.com/cline/cline/blob/271201e0432e841a32e04ed4b00ee95d75cf7624/sdk/packages/core/src/session/checkpoint-restore.ts#L43) |

### 代码阅读、编辑与评审

| 产品 | 重点问题 | 实现入口 |
|---|---|---|
| [Plannotator](ade/009-plannotator.md) | 一次评审最终交还什么 | [review-output.ts L17](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/apps/hook/server/review-output.ts#L17) |
| [Agent Orchestrator（Orchestrator.inc）](ade/011-agent-orchestrator.md) | 让 PR 反馈回到原任务 | [reactions.go L209](https://github.com/OrchestratorInc/agent-orchestrator/blob/b7b948156ae3f374fba6c6b3603c24902f06e505/backend/internal/lifecycle/reactions.go#L209) |
| [Aider](harness/011-aider.md) | 仓库地图如何塞进有限上下文 | [repomap.py L49](https://github.com/Aider-AI/aider/blob/5dc9490bb35f9729ef2c95d00a19ccd30c26339c/aider/repomap.py#L49) |
| [oh-my-pi（omp）](harness/013-oh-my-pi.md) | 从读文件到写补丁之间发生变化 | [apply.rs L124](https://github.com/can1357/oh-my-pi/blob/6db4edd21a3df136a0609e4f59028674f1f761f3/crates/edit/src/modes/hashline/apply.rs#L124) |

### 上下文、模型选择与记忆

| 产品 | 重点问题 | 实现入口 |
|---|---|---|
| [Hermes Agent（运行时）](harness/002-hermes-agent.md) | 长任务中怎样压缩上下文 | [context_compressor.py L1](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/agent/context_compressor.py#L1) |
| [Codewhale（原 DeepSeek-TUI）](harness/012-codewhale.md) | 压缩后哪些信息必须还在 | [survival_contract.rs L11](https://github.com/codewhale-hq/Codewhale/blob/2e69fed89fe93acb1f874a89d65b011cc34461d0/crates/engine/src/compaction/survival_contract.rs#L11) |
| [Deep Agents](harness/014-deepagents.md) | 同一个文件工具如何访问多种存储 | [composite.py L231](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/deepagents/deepagents/backends/composite.py#L231) |
| [OpenClaw（个人助手）](personal-agent/001-openclaw.md) | 长期记忆中如何找回一条具体决定 | [hybrid.ts L84](https://github.com/openclaw/openclaw/blob/89cbe08034664da20a915755da54b84477738d7b/extensions/memory-core/src/memory/hybrid.ts#L84) |
| [Hermes Agent（个人助手）](personal-agent/002-hermes-agent.md) | 批准一条长期记忆修改时如何避免误改 | [memory_tool.py L64](https://github.com/NousResearch/hermes-agent/blob/be5010b969805c1d447dd1f16d915016bf220502/tools/memory_tool.py#L64) |
| [nanobot](personal-agent/003-nanobot.md) | 压缩一次对话后，哪些内容进入长期记忆 | [memory.py L77](https://github.com/HKUDS/nanobot/blob/d595697ff98eb1b6cd1c6597fc46b7f27630833f/nanobot/agent/memory.py#L77) |
| [CowAgent](personal-agent/004-cowagent.md) | 模型检索服务失败时还剩什么 | [manager.py L92](https://github.com/zhayujie/CowAgent/blob/bbcd9dd88dce1281f6bf4f7170cfcf7329c28ab0/agent/memory/manager.py#L92) |
| [Khoj](personal-agent/007-khoj.md) | 检索结果如何定位回原始资料 | [text_search.py L99](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/src/khoj/search_type/text_search.py#L99) |
| [OpenJarvis](personal-agent/011-openjarvis.md) | 按历史表现自动选择模型 | [learned_router.py L53](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/src/openjarvis/learning/routing/learned_router.py#L53) |
| [Leon](personal-agent/012-leon.md) | 常驻助手如何刷新设备上下文 | [context-file.ts L1](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/context-manager/context-file.ts#L1) |
| [OpenHarness / ohmo](personal-agent/013-openharness.md) | 结束对话后如何形成可复用规则 | [session_hook.py L22](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/src/openharness/personalization/session_hook.py#L22) |
| [NullClaw](personal-agent/017-nullclaw.md) | 多条记忆如何分配输入预算 | [memory_loader.zig L14](https://github.com/nullclaw/nullclaw/blob/5f1cade05c19b6ecdfb9565ae3305e892e484da9/src/agent/memory_loader.zig#L14) |

### 通知、渠道、调度与设备

| 产品 | 重点问题 | 实现入口 |
|---|---|---|
| [cmux](ade/004-cmux.md) | 把通知带回需要处理的终端 | [AgentHookNotificationPolicy.swift L10](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/CLI/AgentHookNotificationPolicy.swift#L10) |
| [Open Island（open-vibe-island）](ade/019-open-vibe-island.md) | 用户卸载 hook 后，下一次启动怎么办 | [AgentHookIntent.swift L3](https://github.com/Octane0411/open-vibe-island/blob/da67b31037fe33b95bd4d8658783d6a3f4bc9b1c/Sources/OpenIslandCore/AgentHookIntent.swift#L3) |
| [OpenHands](harness/007-openhands.md) | 先确定执行环境，再决定谁审批 | [acp-service.api.ts L111](https://github.com/OpenHands/OpenHands/blob/820efc5da1f3ad1a87e093dcf9438f18c3b312d7/src/api/acp-service/acp-service.api.ts#L111) |
| [AstrBot](personal-agent/005-astrbot.md) | 群消息如何到达插件和模型 | [stage_order.py L3](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/astrbot/core/pipeline/stage_order.py#L3) |
| [PicoClaw](personal-agent/010-picoclaw.md) | 后台巡查结果要送到哪里 | [service.go L27](https://github.com/sipeed/picoclaw/blob/bbf6893ca7afad27f1d00a0f5a45982a549c6ed6/pkg/heartbeat/service.go#L27) |
| [Octop](personal-agent/014-octop.md) | 主动提醒怎样避免打断用户 | [scheduler.py L1](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/src/octop/infra/proactive/scheduler.py#L1) |
| [Moltis](personal-agent/020-moltis.md) | 配对请求过期和撤销一台已配对设备 | [pairing.rs L109](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/crates/gateway/src/pairing.rs#L109) |
| [PhoneClaw](personal-agent/022-phoneclaw.md) | 发现 Mac、允许设备、选用模型 | [GatewayApp.swift L577](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/MacGateway/Sources/PhoneClawGateway/GatewayApp.swift#L577) |

### 本机发现专题

| 产品 | 重点问题 | 实现入口 |
|---|---|---|
| [Herdr Core](ade/herdr-core.md) | Herdr 的终端接续与程序丢失 | [holder.rs L1](https://github.com/herdrdev/herdr-core/blob/81a2cb67c8bd6d3bb6cf777ce5eeab457aee8543/crates/herdr-core/src/holder.rs#L1) |
| [Orca](ade/orca.md) | Orca 如何在目标主机确认 Agent 可用 | [installed-agent-detection.ts L103](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/preflight/installed-agent-detection.ts#L103) |
| [Paseo](ade/paseo.md) | Paseo 如何把同一个终端搬到另一块屏幕 | [terminal-replay.ts L12](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/terminal/terminal-replay.ts#L12) |

## 证据范围与版本

- **收录范围**　原调研有 60 篇产品笔记。OpenClaw 和 Hermes 在两类中出现，分别从运行时和个人助手角度分析，合计 58 个产品。另补三款本机发现产品，共 61 个产品、63 个案例。榜单中仅用于筛选、明确未进入详细调研的候选和周边生态不在这次逐项核读范围。
- **版本**　主仓库沿用各篇顶部的固定提交。Herdr 只核公开的 herdr-core。OpenHands 另核 [Software Agent SDK](https://github.com/OpenHands/software-agent-sdk/tree/09115bcf248786797ef8182d69d863caacf8dc04)。两篇 OpenClaw 沿用各自的提交，统一目录按 Harness 版本收录一次。功能矩阵补充已确认的条目，历史星数和主观排名保留原日期。
- **资料目录**　[sources.html](sources.html) 记录 62 个公开仓库的 26,214 条文档路径，以及从 31 个官方站点索引取得的 5,359 个链接。仓库侧收录 Markdown、MDX、RST 和 AsciiDoc，过滤常见第三方依赖、测试数据和生成的 OpenWiki。站点侧从公开的 llms.txt 或 sitemap 提取对应网址前缀下的链接。目录包含翻译、开发指南、设计稿和更新日志，官网与仓库可能收录同一主题。目录不包含文档全文。
- **核读深度**　已对清单中的非空仓库文件和可取得的网页正文进行自动主题分析，按产品和功能核读重点资料及实现。未逐页精读所有资料，也未对每款产品做安装或账号实测。详见[逐产品覆盖表](products.md)。没有独立文档站的项目从仓库 README 与随附资料入手。未取得站点索引的产品可能还有站外手册。沿用的“目录”“？”和“部分”表示结论仍有限。设计稿说明产品意图，具体版本行为以可定位的实现为准。
- **复查方法**　升级参考版本时先核对笔记中的提交，再沿链接检查当前文档、入口、持久化和异常处理。若行为改变，同步修改产品笔记和对应分类报告。不要仅凭网页列出的能力推断本机 CLI 已支持。

## 影响开发的勘误

| 位置 | 本次核实 | 对设计的影响 |
|---|---|---|
| [cmux](ade/004-cmux.md) | 原表只列终端审批。[Feed 指南](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/docs/feed.md)和[socket 路由](https://github.com/manaflow-ai/cmux/blob/046874b34187e9a1b50eb6f49de60ea2d9b85bc6/Sources/TerminalController.swift#L1853)还支持侧栏处理 | 按来源补充权限、计划、提问与通知的差异 |
| [Paradev](ade/008-paradev.md) | 原表只列 PTY 与终端审批。[Chat 文档](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/apps/docs/content/docs/chat.mdx)和[ACP 适配器](https://github.com/ParadevAI/Paradev/blob/1ec7b86c304bb783b136dcc67abd91ca970f46a0/packages/chat-runtime/src/harness/acp/acpAdapter.ts#L346)还提供结构化事件和审批 | 补录 Chat、排队、引导及原生分叉，并重算矩阵 |
| [OmO](harness/009-oh-my-openagent.md) | [早期设计](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/docs/reference/computer-run-sandbox-threat-model.md)只描述 QuickJS 方案。[运行时代码](https://github.com/code-yeongyu/oh-my-openagent/blob/5f045390e73e84a9e956654553e47655d8b31b70/packages/senpi-desktop-service/src/run/runtime.ts#L31)已有可选实现 | 区分默认 vm 与可选 QuickJS，并限定到模型脚本 |
| [ZeroClaw](personal-agent/008-zeroclaw.md) | 旧笔记把外设事件算作 SOP 实时来源。[事件类型](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/crates/zeroclaw-runtime/src/sop/types.rs#L168)和[事件接入说明](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/docs/book/src/sop/fan-in/overview.md#L22)均注明未接入 | 区分可解析的声明与已有监听器的触发方式 |
| [Ekko Studio](ade/015-ekko-studio.md) | [旧工作流说明](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/docs/workflow.md#L3) 称只保存定义。该提交的[路由](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/studio/routes/workflows.ts#L17)与[控制器](https://github.com/EKKOLearnAI/ekko-studio/blob/3fec2a68b69fbe84fe75dd74430c22a2acfab3a7/packages/server/src/modules/studio/controllers/workflows.ts#L665)已调用执行管理器 | 补列运行、停止、审批、定时和节点重跑，保留旧文的版本提示 |
| [LobsterAI](personal-agent/019-lobsterai.md) | [旧架构说明](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/docs/architecture-openclaw-gui-cowork.md#L5) 列出 OpenClaw 和 yd_cowork。[当前路由](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/src/main/libs/agentEngine/coworkEngineRouter.ts#L57)绑定 DSH | 以当前代码与 [README](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/README.md#L124) 描述运行时，旧文标为历史 |
| [Qwen Code](harness/015-qwen-code.md) | 原表只计实验 HTTP 入口。[开发指南](https://github.com/QwenLM/qwen-code/blob/f6db90d2ba0e6dfc12c80a14f0a6fbd63241bcaf/docs/developers/architecture.md)和 [ACP 实现](https://github.com/QwenLM/qwen-code/blob/f6db90d2ba0e6dfc12c80a14f0a6fbd63241bcaf/packages/cli/src/acp-integration/acpAgent.ts#L3263)还有独立标准输入输出入口 | 单列 `qwen --acp`，与 `qwen serve` 分开 |
| [Kilo Code](harness/017-kilocode.md) | 原表未确认保留 ACP。[命令表](https://github.com/Kilo-Org/kilocode/blob/ab82cc1e44dedcca6280cf30f57e539e9ffa266b/packages/kilo-docs/markdoc/partials/cli-commands-table.md#L5)和 [CLI 注册](https://github.com/Kilo-Org/kilocode/blob/ab82cc1e44dedcca6280cf30f57e539e9ffa266b/packages/opencode/src/cli/cmd/acp.ts#L9)均提供 `kilo acp` | 计入 ACP 服务端，可用性仍需按安装版本验证 |
| [Codex 回退](harness/004-codex.md) | [协议说明](https://github.com/openai/codex/blob/3ce49efb2151da65cd03d45b6ba46441b7edcfcd/codex-rs/app-server/README.md#L842) 移除了旧回退请求。[参数定义](https://github.com/openai/codex/blob/3ce49efb2151da65cd03d45b6ba46441b7edcfcd/codex-rs/app-server-protocol/schema/typescript/v2/ThreadRevertParams.ts#L5) 限定为分页对话历史 | 已从接入建议删除旧方法，文件恢复另列 |
| [Codex 队列](harness-products.md) | [方法表](https://github.com/openai/codex/blob/3ce49efb2151da65cd03d45b6ba46441b7edcfcd/codex-rs/app-server-protocol/src/protocol/common.rs#L695) 标注实验能力。[现有握手](../../src/Core/LoomCore/Agents/CodexAdapter.swift#L48) 只发客户端信息 | 更正为协商 `capabilities.experimentalApi` 并准备降级 |
| [Loom 现状列](ade-feature-report.md#5-附加功能哪些产品具备) | 12-10 已有[系统通知与菜单栏](../architecture/macos-app.md#通知角标与菜单栏)、每回合用量与失败分类；12-13 新增[下一轮排队](../architecture/runtime.md#下一轮排队) | ADE、Harness 矩阵及相关产品笔记改为已有或部分，选题时不再把这些列为缺口 |
| [本机发现](local-agent-discovery.md) | 12-02 写作时 loomd、终端页 PTY、通用 ACP 与 OpenCode ACP 均未实现，现已上线 | 正文保留原建议，补注实现位置 |
| [Happy 权限](ade/006-happy.md) | [上游说明](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/docs/permission-resolution.md#L9) 漏列 auto。[类型](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/api/types.ts#L41) 与[转换函数](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/claude/utils/permissionMode.ts#L23) 已包含 | 统一枚举修订为八种，Claude 端保留五种。界面应说明有效值 |
