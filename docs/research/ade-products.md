# ADE 产品调研：GitHub 星数排名

> 2026-12-14 补查　[逐款功能、架构与资料范围](products.md) · [按主题查原文](sources.html) · [开发参考](README.md)。沿用初查的产品样本与星数，已核实的功能项按新证据更新。

2026-12-10。状态：**排名与 19 个项目的详细调研已完成**。每个项目一篇笔记，按星数编号 001–019，放在 [ade/](ade/) 下；功能分层、通信方式和逐产品功能见 [ADE 功能报告](ade-feature-report.md)；本文末尾是[跨产品功能矩阵](#跨产品功能矩阵)和[对 Loom 的启示](#对-loom-的启示)。

## 范围与方法

ADE（Agentic Development Environment）在此指：以编码 Agent（Claude Code、Codex、OpenCode、ACP 程序等）为中心，提供会话托管、并行运行、worktree 隔离、diff 审阅、终端托管或远程接续的产品。编码 Agent 本身（OpenCode、Qwen Code 等）、skill/插件、账号与 provider 切换器、用量统计、记忆和上下文工具不计入；编码 Agent 本身见 [Harness 调研](harness-products.md)。

检索过程：

1. GitHub 话题检索 17 个：`claude-code`、`coding-agents`、`coding-agent`、`agentic-coding`、`ai-coding`、`codex`、`codex-cli`、`gemini-cli`、`opencode`、`agent-client-protocol`、`git-worktree`、`worktree`、`vibe-coding`、`claude-code-gui`、`agent-orchestration`、`ai-agents-orchestration`、`ade`。
2. 关键词检索 15 组：`agentic development`、`orchestrate coding agents`、`parallel agents worktree`、`coding agents desktop`、`claude code desktop`、`claude code ui`、`claude code web ui`、`claude code mobile`、`codex gui`、`multiple claude code sessions`、`kanban coding agents`、`ai coding workspace`、`agent workbench`、`acp client`、`agent manager terminal`。
3. 每次按星数取前 60 条，共 1679 条，去重后 400 星以上的有 528 个仓库。逐条按上面的定义筛选，并补入搜索没有命中的已知项目（如 Vibe Kanban、opcode）。
4. 星数、语言、最近推送和归档状态用 GitHub GraphQL API 在同一天统一取值。星数只反映热度，不代表与 Loom 的相关度。

「形态」按仓库描述初判，详细调研时核实。

## 排名（1000 星以上，共 63 个）

| # | 项目 | ★ | 语言 | 最近推送 | 形态 | 简介 | 备注 |
|---|---|---:|---|---|---|---|---|
| 1 | [stablyai/orca](https://github.com/stablyai/orca) | 171,984 | TypeScript | 12-10 | 桌面 + 移动 + 远程 | 用自己的订阅运行一组 Agent（Claude Code、Codex 等） | [专题与三篇补充笔记](products.md#终端与跨设备工作台) |
| 2 | [pingdotgg/t3code](https://github.com/pingdotgg/t3code) | 95,485 | TypeScript | 12-10 | 桌面 / Web / 移动 | 从任意电脑或手机控制 Claude Code、Codex | |
| 3 | [warpdotdev/warp](https://github.com/warpdotdev/warp) | 66,277 | Rust | 12-10 | 终端 | 源自终端的 ADE | |
| 4 | [herdrdev/herdr](https://github.com/herdrdev/herdr) | 55,093 | Rust | 12-05 | 终端运行时 | 编码 Agent 的运行时 | [专题与三篇补充笔记](products.md#终端与跨设备工作台) |
| 5 | [iOfficeAI/AionUi](https://github.com/iOfficeAI/AionUi) | 34,772 | TypeScript | 11-05 | 桌面 | 面向 Claude Code、Codex、OpenCode 等 20+ CLI Agent 的 Cowork App | |
| 6 | [manaflow-ai/cmux](https://github.com/manaflow-ai/cmux) | 29,142 | Swift | 12-10 | 终端（macOS） | 基于 Ghostty 的终端，竖向标签和 Agent 通知 | Swift 原生 |
| 7 | [BloopAI/vibe-kanban](https://github.com/BloopAI/vibe-kanban) | 28,960 | Rust | 12-05 | 看板 / Web | 用任务看板驱动 Claude Code、Codex 等 | |
| 8 | [getpaseo/paseo](https://github.com/getpaseo/paseo) | 27,733 | TypeScript | 12-10 | 桌面 + 移动 | 从桌面和手机编排多个编码 Agent | [专题与三篇补充笔记](products.md#终端与跨设备工作台) |
| 9 | [slopus/happy](https://github.com/slopus/happy) | 25,026 | Swift | 12-10 | 移动 + 桌面 | 一个 App 编排 Claude、Codex、Grok | Swift 原生 |
| 10 | [winfunc/opcode](https://github.com/winfunc/opcode) | 22,496 | TypeScript | 11-06 | 桌面 | Claude Code GUI：自定义 Agent、会话管理、后台 Agent | 原 Claudia；仅 Claude Code |
| 11 | [ParadevAI/Paradev](https://github.com/ParadevAI/Paradev) | 17,341 | TypeScript | 12-10 | 桌面 | 开源 Codex App / Conductor 替代，并行编排 Agent | 原 superset-sh/superset |
| 12 | [backnotprop/plannotator](https://github.com/backnotprop/plannotator) | 17,126 | TypeScript | 12-10 | 计划 / 审阅 | 计划标注、代码审阅，一键把反馈发回 Agent | |
| 13 | [NanmiCoder/cc-haha](https://github.com/NanmiCoder/cc-haha) | 15,793 | TypeScript | 12-10 | 桌面 | Claude Code / Agent 桌面工作台：多 Agent、worktree、diff、技能市场 | |
| 14 | [OrchestratorInc/agent-orchestrator](https://github.com/OrchestratorInc/agent-orchestrator) | 15,734 | TypeScript | 12-10 | 桌面 + 移动 | 从任务到合并 PR，规划、运行和监督一组 Agent | |
| 15 | [siteboon/claudecodeui](https://github.com/siteboon/claudecodeui) | 14,966 | TypeScript | 12-10 | Web / 移动 | CloudCLI：网页和手机管理 Claude Code、Codex 等会话 | |
| 16 | [openchamber/openchamber](https://github.com/openchamber/openchamber) | 13,657 | TypeScript | 12-10 | 桌面 / Web | 基于 OpenCode 的 ADE | |
| 17 | [humanlayer/humanlayer](https://github.com/humanlayer/humanlayer) | 13,024 | TypeScript | 12-06 | 多人工作区 | 多人协作的编码 Agent 工作区 | |
| 18 | [EKKOLearnAI/ekko-studio](https://github.com/EKKOLearnAI/ekko-studio) | 11,933 | TypeScript | 12-10 | 通用工作台 | 多 Agent 对话、编码、可视化流程 | 是否接入外部 CLI 待核实 |
| 19 | [smtg-ai/claude-squad](https://github.com/smtg-ai/claude-squad) | 8,960 | Go | 11-13 | TUI | 管理多个终端 Agent | |
| 20 | [JetBrains/thinkrail](https://github.com/JetBrains/thinkrail) | 8,588 | TypeScript | 12-10 | IDE | 越用越好的 Agentic IDE | 是否接入外部 CLI 待核实 |
| 21 | [YaoApp/yao](https://github.com/YaoApp/yao) | 8,382 | Go | 12-06 | 看板 / 多端 | 所有 Agent 和工作区集中管理，任务看板，自托管 | |
| 22 | [Gaurav-Gosain/tuios](https://github.com/Gaurav-Gosain/tuios) | 6,953 | Go | 12-10 | 终端窗口管理 | 感知 Agent 状态的终端窗口管理器，统一收件箱 | |
| 23 | [stagewise-io/stagewise](https://github.com/stagewise-io/stagewise) | 6,836 | TypeScript | 12-10 | IDE | 开源 Agentic IDE：编排 Agent、应用预览、git 流程 | |
| 24 | [get-bb/bb](https://github.com/get-bb/bb) | 6,623 | TypeScript | 12-10 | IDE | 自我构建的 Agent IDE | 定位待核实 |
| 25 | [builderz-labs/mission-control](https://github.com/builderz-labs/mission-control) | 6,568 | TypeScript | 12-09 | 控制面 | 自托管：派发任务、审阅运行、统计花费 | |
| 26 | [generalaction/emdash](https://github.com/generalaction/emdash) | 6,369 | TypeScript | 12-10 | 桌面 | 并行运行编码 Agent，worktree 隔离，支持 SSH | |
| 27 | [tw93/Kaku](https://github.com/tw93/Kaku) | 6,304 | Rust | 12-10 | 终端（macOS） | 快速、对 AI 友好的 Mac 终端 | |
| 28 | [tiann/hapi](https://github.com/tiann/hapi) | 5,588 | TypeScript | 12-08 | 远程 / 移动 | Codex、Claude Code、OpenCode 等的随时随地客户端 | |
| 29 | [agent-of-empires/agent-of-empires](https://github.com/agent-of-empires/agent-of-empires) | 5,506 | Rust | 12-10 | TUI + Web | TUI 或网页管理多个 Agent，便于手机访问 | |
| 30 | [spacering-net/codeg](https://github.com/spacering-net/codeg) | 4,943 | Rust | 12-10 | 桌面 / 自托管 | 聚合多个 Agent 会话的协作工作区 | |
| 31 | [amantus-ai/vibetunnel](https://github.com/amantus-ai/vibetunnel) | 4,710 | TypeScript | 08-05 | 远程 / Web | 浏览器变终端，远程指挥 Agent | 8 月后无推送 |
| 32 | [zhukunpenglinyutong/desktop-cc-gui](https://github.com/zhukunpenglinyutong/desktop-cc-gui) | 4,662 | TypeScript | 12-10 | 桌面 | 多引擎 AI 编码桌面客户端（Tauri） | |
| 33 | [Dimillian/CodexMonitor](https://github.com/Dimillian/CodexMonitor) | 4,387 | TypeScript | 03-26 | 桌面 | 监控 Codex 的 App | 3 月后无推送 |
| 34 | [anymorph-ai/morph-code](https://github.com/anymorph-ai/morph-code) | 4,061 | Swift | 12-10 | 桌面（macOS） | SwiftUI + Go 的 Agent 工作室：网页预览、worktree、PTY 终端 | Swift 原生 |
| 35 | [BytePioneer-AI/codex-host](https://github.com/BytePioneer-AI/codex-host) | 3,964 | TypeScript | 12-10 | 桌面 | 多 Agent 编码 GUI：跨 harness 委派、群聊、跨机器协作 | |
| 36 | [zeronsh/zeron](https://github.com/zeronsh/zeron) | 3,911 | Rust | 12-10 | 控制面 | Claude Code、Codex、Cursor 等的原生控制面 | |
| 37 | [SeemSeam/claude_codex_bridge](https://github.com/SeemSeam/claude_codex_bridge) | 3,649 | Python | 12-06 | 终端 | 可见的多 Agent CLI 工作区 | |
| 38 | [batrachianai/toad](https://github.com/batrachianai/toad) | 3,528 | Python | 05-26 | TUI | 终端中的统一 AI 界面，ACP 客户端 | 5 月后无推送 |
| 39 | [omnara-ai/omnara](https://github.com/omnara-ai/omnara) | 3,487 | Go | 12-10 | 托管平台 | 可自托管的托管 Agent 平台 | |
| 40 | [Gentleman-Programming/gentle-shell](https://github.com/Gentleman-Programming/gentle-shell) | 3,349 | TypeScript | 12-10 | 终端 | 并行 Agent、任务、diff、权限控制集中在终端界面 | 以 Pi 为主 |
| 41 | [compozy/compozy](https://github.com/compozy/compozy) | 2,939 | Go | 12-10 | 控制面 | 查看并接管所有 Claude Code、Codex、Cursor 会话 | |
| 42 | [happier-dev/happier](https://github.com/happier-dev/happier) | 2,715 | TypeScript | 12-10 | Web / 桌面 / 移动 | 多 Agent 客户端，端到端加密 | |
| 43 | [NeuralNomadsAI/CodeNomad](https://github.com/NeuralNomadsAI/CodeNomad) | 2,683 | Rust | 12-10 | 桌面 | AI 编码指挥中心 | |
| 44 | [eneskirca/nodeterm](https://github.com/eneskirca/nodeterm) | 2,603 | TypeScript | 12-10 | 终端画布 | tmux 终端以节点形式放在无限画布上 | |
| 45 | [ovis-sh/ovis](https://github.com/ovis-sh/ovis) | 2,379 | TypeScript | 12-10 | 远程 / 移动 | 在桌面、手机、浏览器与本机 Agent 对话并一键答复 | |
| 46 | [davidondrej/cloudroom](https://github.com/davidondrej/cloudroom) | 2,362 | TypeScript | 12-10 | 云沙箱 | Agent 在沙箱中运行，会话可在 Mac 与云之间迁移 | |
| 47 | [maxritter/qualitylayer](https://github.com/maxritter/qualitylayer) | 2,180 | TypeScript | 12-10 | 计划 / 验证 | 用常用 Agent 规划、实现和验证 | |
| 48 | [nimbalyst/nimbalyst](https://github.com/nimbalyst/nimbalyst) | 2,165 | TypeScript | 12-10 | 桌面 | 可视化工作区：并行 Agent，markdown/原型/图表编辑，任务跟踪 | 原 stravu/crystal（3,132 星，已停更） |
| 49 | [Octane0411/open-vibe-island](https://github.com/Octane0411/open-vibe-island) | 2,123 | Swift | 12-09 | macOS 控制中心 | 监控会话、审批操作、一键跳回 | Swift 原生 |
| 50 | [coder/xum](https://github.com/coder/xum) | 2,082 | TypeScript | 12-10 | 桌面 | 隔离、并行的 Agent 开发桌面 App | 原 coder/mux |
| 51 | [awslabs/cli-agent-orchestrator](https://github.com/awslabs/cli-agent-orchestrator) | 1,944 | Python | 12-10 | tmux 编排 | 在隔离 tmux 会话中协调多个编码 CLI | |
| 52 | [LodyAI/Lody](https://github.com/LodyAI/Lody) | 1,924 | TypeScript | 12-10 | 团队 / 移动 | 在手机和桌面与团队共享编码 Agent | |
| 53 | [standardagents/dmux](https://github.com/standardagents/dmux) | 1,828 | HTML | 08-16 | TUI | worktree 与编码 Agent 的多路复用器 | |
| 54 | [fynnfluegge/agtx](https://github.com/fynnfluegge/agtx) | 1,762 | Rust | 11-29 | TUI 看板 | 编码 Agent 的「黑板」 | |
| 55 | [preset-io/agor](https://github.com/preset-io/agor) | 1,505 | TypeScript | 12-10 | 多人画布 | 团队与 Agent 共用的多人空间 | |
| 56 | [coollabsio/jean](https://github.com/coollabsio/jean) | 1,466 | TypeScript | 12-10 | 桌面 | 面向 AI Agent 的开发环境 | |
| 57 | [asheshgoplani/agent-deck](https://github.com/asheshgoplani/agent-deck) | 1,383 | Go | 12-10 | TUI | 编码 Agent 的终端会话管理器 | |
| 58 | [ChesterRa/cccc](https://github.com/ChesterRa/cccc) | 1,371 | Rust | 12-08 | 群聊协调 | 像群聊一样协调 Agent，已读回执、手机远程 | |
| 59 | [dohooo/helmor](https://github.com/dohooo/helmor) | 1,330 | TypeScript | 08-22 | 桌面 | 本地多 Agent 开发工作台 | |
| 60 | [kdlbs/kandev](https://github.com/kdlbs/kandev) | 1,269 | Go | 12-10 | 看板 | AI 看板与开发环境：编排、审阅、开 PR | |
| 61 | [flyhero/antumi](https://github.com/flyhero/antumi) | 1,182 | TypeScript | 12-10 | 桌面 | 多 Agent 工作台，额度可见，用完自动切换 | |
| 62 | [K9i-0/sozoro](https://github.com/K9i-0/sozoro) | 1,131 | Dart | 12-10 | 移动优先 | 自托管、移动优先的 ADE | |
| 63 | [johannesjo/parallel-code](https://github.com/johannesjo/parallel-code) | 1,121 | TypeScript | 12-10 | 桌面 | 在并行 worktree 运行多个 Agent，合并前核对 | |

最近推送一列均为 2026 年。

## 1000 星以下、定位明确的

| 项目 | ★ | 语言 | 简介 |
|---|---:|---|---|
| [termio-sh/termio](https://github.com/termio-sh/termio) | 735 | Swift | 终端优先的 ADE，tmux 替代 |
| [greenfield-inc/Pane](https://github.com/greenfield-inc/Pane) | 725 | TypeScript | 终端优先、与 Agent 无关的管理器 |
| [cloveric/tarobird](https://github.com/cloveric/tarobird) | 566 | TypeScript | 聊天软件式的自托管 ADE |
| [vicoa-ai/vicoa](https://github.com/vicoa-ai/vicoa) | 562 | Python | 从桌面、手机、VPS 运行 Agent 团队 |
| [formulahendry/acp-ui](https://github.com/formulahendry/acp-ui) | 524 | Vue | 跨平台 ACP 客户端 |
| [savannahfeder/agentbox](https://github.com/savannahfeder/agentbox) | 488 | TypeScript | 几十个 Agent 并行，像回邮件一样答复 |
| [x-man-git/Async](https://github.com/x-man-git/Async) | 474 | TypeScript | 对话、计划、执行与项目导航合一的桌面工作区 |
| [kaanozhan/Frame](https://github.com/kaanozhan/Frame) | 464 | JavaScript | 规格驱动的 ADE |
| [OpenSource03/harnss](https://github.com/OpenSource03/harnss) | 400 | TypeScript | 基于 ACP 的桌面客户端，工具调用可视化 |
| [bearlyai/OpenADE](https://github.com/bearlyai/OpenADE) | 380 | TypeScript | ADE |
| [imbue-ai/sculptor](https://github.com/imbue-ai/sculptor) | 290 | Python | 并行编码 Agent |

## 未列入排名

| 类型 | 项目 | 原因 |
|---|---|---|
| 相邻大型项目 | [zed-industries/zed](https://github.com/zed-industries/zed)（96.7k）、[OpenHands/OpenHands](https://github.com/OpenHands/OpenHands)（95.3k）、[aaif-goose/goose](https://github.com/aaif-goose/goose)（57.5k） | 编辑器或自带 Agent。只取局部参考，如 Zed 的 ACP Agent 面板 |
| Agent 团队 / 公司编排 | [paperclipai/paperclip](https://github.com/paperclipai/paperclip)（120.9k）、[different-ai/openwork](https://github.com/different-ai/openwork)（24.7k） | 面向通用工作或组织管理，不以开发环境为中心 |
| 周边工具 | [farion1231/cc-switch](https://github.com/farion1231/cc-switch)（160k）、[steipete/CodexBar](https://github.com/steipete/CodexBar)（23.7k）、[Louis-CFM/coucou](https://github.com/Louis-CFM/coucou)（7.6k） | provider 切换、用量统计、刘海监控，不托管会话 |
| IDE 插件 | jetbrains-cc-gui、claudian（Obsidian）等 | 依附宿主编辑器 |
| 已归档 | [21st-dev/1code](https://github.com/21st-dev/1code)（5.6k） | 仓库已归档 |
| 闭源 | Conductor、Codex App、Claude Code Desktop、Cursor | 没有源码可读 |

## 详细调研范围

按星数取排名前 20，去掉已调研的 Orca、Herdr、Paseo，剩 17 个；再补两个排名靠后、与 Loom 技术栈相同的 Swift 原生项目：morph-code（#34）和 open-vibe-island（#49）。共 19 个。

每个项目的详细调研包括：

1. 固定一个提交，记录架构（客户端、后台、Agent 适配方式、存储）。
2. 列出功能清单，并标注 Loom 已有、可借鉴、不适用。
3. 摘出值得在 Loom 迭代中参考的具体实现（附源码链接），以及不宜照搬的做法。

初查时大仓库没有完整下载，而是按固定提交通过 GitHub API 读取文件树和具体文件；笔记开头注明了读取范围。实现细节以笔记中的源码链接为准。

| 编号 | 星数排名 | 笔记 | 一句话 |
|---|---|---|---|
| 001 | 2 | [t3code](ade/001-t3code.md) | 四种权限模式与各 provider 差异表；Queue / Steer；编辑早先提示并回退文件 |
| 002 | 3 | [warp](ade/002-warp.md) | 终端里的结构化 CLI Agent 协议（OSC 777，带版本协商） |
| 003 | 5 | [aionui](ade/003-aionui.md) | 通用 Cowork 应用；ACP 权限 PRD 写得细 |
| 004 | 6 | [cmux](ade/004-cmux.md) | Swift 终端；`--settings` 注入 hook、通知分类、Agent 间消息 |
| 005 | 7 | [vibe-kanban](ade/005-vibe-kanban.md) | 看板驱动工作区；`--resume-session-at`；已停止维护 |
| 006 | 9 | [happy](ade/006-happy.md) | 终端 / 手机之间 local ↔ remote 切换；端到端加密 |
| 007 | 10 | [opcode](ade/007-opcode.md) | Claude Code 桌面 GUI；会话浏览、检查点 |
| 008 | 11 | [paradev](ade/008-paradev.md) | pty-daemon 升级时交接 PTY fd，终端不断 |
| 009 | 12 | [plannotator](ade/009-plannotator.md) | 拦截 `ExitPlanMode` 做计划批注；引导式代码评审 |
| 010 | 13 | [cc-haha](ade/010-cc-haha.md) | 中文桌面工作台；代码来源存疑，只记产品形态 |
| 011 | 14 | [agent-orchestrator](ade/011-agent-orchestrator.md) | provider host 独立于 daemon；显示状态由事实推导 |
| 012 | 15 | [cloudcli](ade/012-cloudcli.md) | Claude Code 的 Web / 移动 UI |
| 013 | 16 | [openchamber](ade/013-openchamber.md) | Session Goals 自动继续；Changes Walkthrough；用量页 |
| 014 | 17 | [humanlayer](ade/014-humanlayer.md) | 任务 > 会话；审批白名单；多仓库 worktree |
| 015 | 18 | [ekko-studio](ade/015-ekko-studio.md) | 多 Agent 工作室；按会话隔离 CLI 配置目录 |
| 016 | 19 | [claude-squad](ade/016-claude-squad.md) | tmux + worktree 的 TUI |
| 017 | 20 | [thinkrail](ade/017-thinkrail.md) | JetBrains 的三层架构；SPEC 图与上下文工件 |
| 018 | 34 | [morph-code](ade/018-morph-code.md) | SwiftUI + Go；Claude 双向 stream-json、按回合 git 检查点、侧问、steer |
| 019 | 49 | [open-vibe-island](ade/019-open-vibe-island.md) | Swift 刘海 / 菜单栏控制中心；hook 桥接失败时放行 |

## 跨产品功能矩阵

「项目」列只列在笔记中核实过的项目，不代表其他项目一定没有。Loom 现状以 README 和当前源码为准。

| 功能 | 项目 | Loom 现状 | 首选参考 |
|---|---|---|---|
| Git worktree 隔离 | claude-squad、vibe-kanban、agent-orchestrator、humanlayer、paradev、openchamber、thinkrail、t3code、cc-haha、opcode、cloudcli | 无 | openchamber（自定义创建命令）、thinkrail（settling）、humanlayer（多仓库） |
| Diff 审阅、行评论回送 Agent | vibe-kanban、plannotator、openchamber、paradev、cc-haha、humanlayer、claude-squad | 无 | plannotator（引导式评审）、openchamber（Walkthrough） |
| 权限模式 | t3code（4 档）、openchamber（3 档）、cc-haha（5 档）、happy（8 种）、aionui（允许 / 本会话始终允许 / 拒绝） | 已有三档与审批卡片 | t3code 的 provider 差异表、aionui 的权限 PRD |
| 审批白名单、超时 | humanlayer、aionui | 无 | humanlayer whitelist.ts |
| 计划评审 | plannotator、vibe-kanban | 无 | plannotator（`ExitPlanMode` 权限请求） |
| 回合中 steer / 排队 | morph-code、t3code、vibe-kanban、paradev、cloudcli | 部分（下一轮排队，无 steer） | morph-code、t3code |
| Fork、编辑早先消息、回到某条消息 | morph-code、t3code、vibe-kanban、happy、opcode、paradev、agent-orchestrator、cloudcli | 无 | vibe-kanban（`--resume-session-at`）、morph-code（`--fork-session`） |
| 按回合检查点 / 撤销 | morph-code、opcode、t3code、cc-haha | 无 | morph-code（独立对象库） |
| 侧问（不进入主会话） | morph-code、cloudcli | 无 | morph-code Side Chat |
| 导入原生 CLI 会话 | opcode、cloudcli、cmux、morph-code | 无 | opcode |
| 终端托管 + Agent 状态上报 | cmux、warp、paradev、open-vibe-island、claude-squad、agent-orchestrator | 已有（OSC 7501） | warp（协议版本）、cmux（hook 分类） |
| Hook 注入方式 | cmux（`--settings`）；warp、plannotator、open-vibe-island（插件或全局配置） | 已用启动参数注入 | cmux |
| 通知与注意力分级 | cmux、open-vibe-island、agent-orchestrator、openchamber、happy | 已有（关注状态、系统通知、菜单栏） | cmux AgentHookNotificationPolicy |
| 用量与额度 | openchamber、warp、ekko-studio、cc-haha、t3code | 部分（每回合 token 与费用，无额度） | warp_harness_usage、openchamber 用量页 |
| 错误归类（额度、登录、密钥） | warp | 已有（每回合失败分类、`agent doctor`） | warp harness |
| daemon 重启不中断回合 | paradev（PTY fd 交接）、agent-orchestrator（独立 provider host）、morph-code（自动续跑） | 部分：loomd 重启后把未完成的运行标记为 interrupted，下一回合原生续接；进行中的回合会丢失 | agent-orchestrator ADR 0003 |
| 显示状态由持久事实推导 | agent-orchestrator | 部分 | agent-orchestrator architecture.md |
| 会话目标与自动继续 | openchamber、happy（goal 状态） | 无 | openchamber Session Goals |
| 并发会话配置隔离 | t3code（多个 `CLAUDE_CONFIG_DIR`）、ekko-studio（scoped homes） | 无 | ekko-studio |
| 全局会话搜索 | thinkrail、cc-haha、ekko-studio | 无 | thinkrail ⌘K |
| 终端 UI ↔ 结构化聊天切换 | agent-orchestrator、happy、paradev | 终端页与 Chat 分开 | happy loop.ts |
| 多 Agent 编排、团队 | t3code、warp、aionui、cmux、cc-haha、agent-orchestrator、openchamber、humanlayer、ekko-studio | 不在当前范围 | — |
| 远程 / 手机访问 | happy、cloudcli、agent-orchestrator、aionui、cc-haha、ekko-studio、t3code、humanlayer | 不在当前范围 | happy（端到端加密） |

## 对 Loom 的启示

按与 Loom 现有架构（loomd + Unix socket + SQLite，Codex app-server / Claude stream-json / ACP）的契合度和用户价值排序：

1. **worktree 与 git 面板**：新会话可选「当前工作树 / 隔离 worktree」；本轮改动逐文件 diff；diff 行评论作为下一条消息发回 Agent。几乎所有同类产品都有，是 Loom 最大的缺口。
2. **回合控制**：回合中排队或 steer、编辑早先消息、fork、侧问。（2026-12-13 已实现下一轮排队，其余待做。）用适配器能力标记控制可用性（Claude 用 `--resume-session-at` / `--fork-session`，Codex app-server 用对应 RPC）。
3. **检查点**：每回合在独立对象库做 git 快照，不污染用户分支，支撑「撤销本轮」和编辑早先消息时回退文件（参考 morph-code）。
4. **daemon 升级不中断**：目前 loomd 重启只能把进行中的运行标记为中断。把 Agent 进程放到 loomd 之外的会话 host，通过用户私有 Unix socket 重连（参考 agent-orchestrator ADR 0003）；终端页可考虑 PTY fd 交接（参考 paradev）。
5. **注意力与通知**：区分需要审批、需要回答、已完成、失败；菜单栏或系统通知；侧栏按「需要我」排序（参考 cmux、agent-orchestrator 的分道）。（2026-12-10 已实现，见 [macOS App](../architecture/macos-app.md#通知角标与菜单栏)。）
6. **审批增强**：计划审批渲染 Markdown 并可批注退回（plannotator）；「本会话始终允许同类操作」与审批超时（aionui、humanlayer）；写一张各 Agent 权限语义对照表（t3code）。
7. **用量与错误**：每回合 token、缓存、耗时；额度、登录、密钥问题单独提示（warp、openchamber）。（2026-12-10 已实现每回合用量与失败分类；账户额度查询待做。）
8. **OSC 7501 协议演进**：增加版本字段与环境变量协商，停止事件带后台任务数（warp）。
9. **会话导入与搜索**：导入 `~/.claude/projects` 等原生会话；全局搜索（opcode、thinkrail）。

不宜照搬的做法：

- 默认或无审批时使用 `--dangerously-skip-permissions`、新会话默认全部授权（vibe-kanban、t3code）。
- 截取屏幕文本来识别和回答审批。
- 往用户的 Claude 全局配置或插件目录写入 hook（warp、plannotator、open-vibe-island）；Loom 继续用启动参数注入。
- 本地 HTTP 端口开放 `Access-Control-Allow-Origin: *` 或无认证（paradev、agent-orchestrator ADR 0007）。
- 代码来源或许可不清的项目（cc-haha）：只参考产品形态。
