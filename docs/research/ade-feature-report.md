# ADE 功能报告

> 2026-12-14 补查　[逐款功能、架构与资料范围](products.md) · [按主题查原文](sources.html) · [开发参考](README.md)。沿用初查的产品样本与星数，已核实的功能项按新证据更新。

2026-12-10。基于 [ADE 产品调研](ade-products.md) 中 19 个项目的源码笔记整理。笔记按 GitHub 星数从高到低编号为 001–019，放在 [ade/](ade/) 下。

阅读说明：

- 「具备」以笔记中读到的 README、产品文档或源码为准，每项都可在对应笔记中找到出处。表中没有列出某个产品，只表示调研中没有看到，不等于确认没有。
- 「？」表示笔记中没有核实。
- 「Agent」指 Claude Code、Codex、OpenCode 等编码 Agent CLI；「本机 Agent」指装在用户电脑上、由用户自己登录的这些 CLI。
- 每节最后一列或最后一段给出 Loom 的现状，便于对照。

## 目录

1. [功能分层与编码](#1-功能分层与编码)
2. [各产品的底层与通信方式](#2-各产品的底层与通信方式)
3. [共用技术](#3-共用技术)
4. [基础功能对照](#4-基础功能对照)
5. [附加功能：哪些产品具备](#5-附加功能哪些产品具备)
6. [逐个产品的功能清单](#6-逐个产品的功能清单)
7. [各产品独有或少见的功能](#7-各产品独有或少见的功能)

## 1. 功能分层与编码

所有功能分三层。后面各节和每篇笔记都用同一套编码。

### 1.1 底层功能（U）

产品如何搭建、如何与 Agent 和用户界面连接。用户看不到，但决定了上层能做什么。

| 编码 | 底层功能 | 说明 |
|---|---|---|
| U1 | 客户端形态 | 原生、Electron、Tauri、Web、TUI、终端 |
| U2 | 后台进程 | 本机 daemon / 服务，或没有后台、由客户端直接拉起 Agent |
| U3 | Agent 驱动方式 | 用什么协议启动、发消息、接收事件：CLI 流式 JSON、Codex app-server、ACP、官方 SDK、进程内调用、终端 |
| U4 | 状态感知通道 | 怎样知道 Agent 在工作、等待输入、已完成：协议事件、hooks、终端转义序列（OSC）、抓屏 |
| U5 | 审批回传通道 | 审批请求怎样到达用户，用户的决定怎样回到 Agent |
| U6 | 客户端与后台的传输 | Unix socket、本机 HTTP + WebSocket / SSE、应用内 IPC |
| U7 | 存储 | SQLite、JSON 文件、直接读取 Agent 自己的会话文件 |
| U8 | 终端托管 | PTY、tmux、外部终端 |

### 1.2 基础功能（B）

一个 ADE 托管 Agent 的最低要求。19 个产品中托管 Agent 的大多具备。

| 编码 | 基础功能 |
|---|---|
| B1 | 接入多个 Agent |
| B2 | 会话管理：新建、续聊、历史 |
| B3 | 结构化消息流与工具活动显示 |
| B4 | 工具审批与权限档位 |
| B5 | 多会话并行 |
| B6 | 项目 / 工作区 |
| B7 | 模型选择 |
| B8 | 内置终端 |

### 1.3 附加功能（A）

基础之外的功能，按用途分组。

| 分组 | 编码与功能 |
|---|---|
| Git 与评审 | A01 Worktree 隔离 · A02 Diff 审阅与行评论回送 · A03 提交、推送与 PR · A04 CI 与评审意见回送 Agent · A05 AI 辅助评审 |
| 回合控制 | A06 回合中排队 / 引导（steer）· A07 分叉、编辑早先消息 · A08 检查点与回退 · A09 侧问 · A10 计划评审 |
| 审批 | A11 审批规则（白名单、本会话始终允许、超时）· A12 模型自动审核档 |
| 状态与可观测 | A13 通知与注意力分级 · A14 用量与额度 · A15 错误归类与运行诊断 · A16 全局状态总览（菜单栏、浮层、跨项目看板） |
| 会话与资料 | A17 导入 / 发现原生 CLI 会话 · A18 全局搜索 · A19 项目知识与规格 |
| 可靠性 | A20 后台升级或重启不中断 · A21 Agent 休眠与恢复 · A22 终端界面与结构化聊天互相切换 |
| 自动化与编排 | A23 会话目标与自动继续 · A24 定时任务与事件自动化 · A25 多 Agent 编排、团队、工作流 · A26 Agent 间消息 · A27 多模型并跑 |
| 集成与扩展 | A28 把 App 能力开放给外部 Agent（CLI / SDK / MCP）· A29 MCP 与技能管理 · A30 自定义 Agent、预设 · A31 并发配置隔离与多账号 · A32 插件 / 扩展 |
| 跨设备与协作 | A33 远程、Web、手机访问 · A34 IM 渠道 · A35 多人协作 |
| 其他 | A36 内置浏览器与预览 · A37 项目脚本（setup、dev server）· A38 任务看板与任务模型 |

## 2. 各产品的底层与通信方式

对应 U1–U7。「与本机 Agent 的通信」一列回答「它怎样驱动用户电脑上的 Agent」。

| 编号 | 产品 | 客户端（U1） | 后台（U2） | 与本机 Agent 的通信（U3） | 状态与审批（U4 / U5） | 客户端与后台（U6） | 存储（U7） |
|---|---|---|---|---|---|---|---|
| 001 | [T3 Code](ade/001-t3code.md) | Electron、Web、Expo 手机端 | Node（Effect）本机服务，可装为用户后台服务 | Claude：官方 Agent SDK；Codex：app-server；Cursor、OpenCode、Kiro、Pi 各有 provider；其他走 ACP | 协议事件；审批经服务转给各客户端 | 本机服务的网络 API，默认只绑定 localhost | 服务端 SQLite，运行投影与待发输入索引 |
| 002 | [Warp](ade/002-warp.md) | Rust 自研 GPU UI | 终端进程本身 | 自带 Agent；第三方 CLI 在终端里以原生界面运行；云端编排时读取 CLI 的会话记录 | 给各 CLI 安装插件，插件经 OSC 777 发出带版本的 JSON 事件 | 进程内 | 本机 SQLite，另有沙箱会话记录 |
| 003 | [AionUi](ade/003-aionui.md) | Electron + React | Electron 主进程启动 AionCore（Rust）后端 | 外部 CLI 主要经 ACP；也有内置 Agent | ACP 权限请求 | Electron IPC | SQLite |
| 004 | [cmux](ade/004-cmux.md) | Swift + AppKit，libghostty 渲染 | App 自身 | CLI 在终端里以原生界面运行 | Claude hooks 经 `--settings` 注入，另有 20 种 Agent 的 hook 配置；环境变量绑定终端；支持的来源可在 Feed 或终端处理 | App 的 CLI 与 socket API | JSON 文件（hook 会话记录） |
| 005 | [Vibe Kanban](ade/005-vibe-kanban.md) | React Web，Tauri 外壳 | Rust（Axum）本机服务 | Claude：双向 stream-json；Codex：app-server；Copilot 等：ACP；其余各有执行器 | 协议事件；Claude 审批走 `--permission-prompt-tool=stdio` + PreToolUse hooks | 本机 HTTP / WebSocket | SQLite（SQLx） |
| 006 | [Happy](ade/006-happy.md) | 原生 iOS、Android；终端 CLI | `happy` CLI 包装进程 + 云端加密中继 | Claude：在终端时是原生界面，手机接管时改用 SDK 驱动；Codex：app-server | 协议事件；审批推送到手机 | 端到端加密中继 | 中继只存密文 |
| 007 | [opcode](ade/007-opcode.md) | Tauri 2 + React | 无独立后台，Tauri Rust 端直接拉起子进程 | 每次发送启动 `claude -p … --output-format stream-json` | 只读流事件；固定跳过权限，没有审批 | Tauri IPC；可选 REST + WebSocket | SQLite + 直接读 `~/.claude/projects/` |
| 008 | [Paradev](ade/008-paradev.md) | Electron + React | host-service + pty-daemon | 终端用 PTY，受支持的 Chat 用 ACP | 终端用本机 HTTP hook 报告状态，Chat 可接收 ACP 审批 | Electron IPC | host-service 使用 SQLite 与 Drizzle |
| 009 | [Plannotator](ade/009-plannotator.md) | 浏览器页面、VS Code 扩展 | Bun 本机服务（按需启动） | 不托管 Agent，通过各 Agent 的插件、hooks 介入 | `PermissionRequest` hook 拦截 `ExitPlanMode`，阻塞等待评审结果 | 本机 HTTP | 计划、批注及版本用 Markdown，版本旁保存 Agent 元数据 JSON |
| 010 | [cc-haha](ade/010-cc-haha.md) | Electron + React；Ink TUI；手机端 | Bun 本机服务 | 自身就是一个终端 Agent；Antigravity 经 ACP | 自身事件 | HTTP + WebSocket | 按项目目录和会话 ID 保存 JSONL |
| 011 | [Agent Orchestrator](ade/011-agent-orchestrator.md) | Electron + React；Flutter 手机端 | Go daemon；每个 Chat 会话一个独立的 provider host | TUI 模式：PTY 中运行原生 CLI；Chat 模式：Codex app-server、ACP（Claude 也经 ACP） | TUI 用 hooks，Chat 用协议事件 | 本机 HTTP；provider host 用回环 TCP + 能力令牌 | SQLite |
| 012 | [CloudCLI](ade/012-cloudcli.md) | React Web，Electron 外壳 | Node 服务 | Claude：官方 Agent SDK；Codex：app-server；OpenCode、Cursor 各有 runtime | 协议事件 | WebSocket（chat、shell 两路） | SQLite + 同步各 CLI 的原生会话文件 |
| 013 | [OpenChamber](ade/013-openchamber.md) | React；Electron、VS Code、PWA、手机 | Bun 服务管理 OpenCode 进程 | 只用 OpenCode，经 OpenCode 服务的 API | OpenCode 事件与权限请求 | 本机 HTTP，默认只监听 127.0.0.1 | OpenCode 自身 |
| 014 | [HumanLayer](ade/014-humanlayer.md) | Electron / Tauri 外壳 + Web | 本机或远程 daemon + 云端 API | Claude：官方 Agent SDK，挂载自己的 MCP 与 hooks；Codex：自建执行器 | hooks + 审批白名单 | 云端 API；Electric 同步 Postgres | Postgres（云端） |
| 015 | [Ekko Studio](ade/015-ekko-studio.md) | Web 客户端、桌面外壳、手机 | Node 服务 | 每个 Agent 一个适配目录；公共 ACP；可按会话隔离配置目录 | 原生事件管生命周期，代理事件管用量 | Socket.IO | SQLite |
| 016 | [Claude Squad](ade/016-claude-squad.md) | Go TUI（Bubble Tea） | 可选 AutoYes 后台进程 | 在 tmux 会话中运行任意 CLI 命令 | 抓屏哈希判断有无更新，匹配提示文字判断等待输入 | 进程内 | JSON 文件 |
| 017 | [ThinkRail](ade/017-thinkrail.md) | React，Electrobun 系统 WebView | Bun engine host | 只运行 pi，进程内调用 SDK | 进程内事件 | HTTP + WebSocket，类型化协议包 | host 用 JSON 文件保存项目与工作区等状态 |
| 018 | [Morph Code](ade/018-morph-code.md) | SwiftUI + AppKit | Go daemon | Claude：stream-json，需要审批时切到双向 + `--permission-prompt-tool stdio`；Codex：app-server；Antigravity：ACP；另有内置 Agent | 协议事件；审批以 `control_request` / `control_response` 往返 | 本机 HTTP + SSE（127.0.0.1:4415） | SQLite + FTS5；独立 git 对象库存检查点 |
| 019 | [Open Island](ade/019-open-vibe-island.md) | Swift（SwiftUI + AppKit）刘海浮层 | App 自身 | 不托管，旁观用户在外部终端运行的 Agent | 各 Agent 的 hooks 调用一个小 CLI，经 Unix socket 把事件送进 App；审批结果由 hook 回写 | Unix socket（换行分隔 JSON） | 会话持久化文件 |
| — | **Loom** | SwiftUI | loomd daemon | Codex：app-server；Claude：stream-json；OpenCode：ACP 或 run；通用 ACP | Chat：协议事件与审批卡片；终端页：OSC 7501，Claude hooks 经启动参数注入 | Unix socket | SQLite |

## 3. 共用技术

### 3.1 驱动 Agent 的协议（U3）

| 技术 | 使用的产品 | Loom |
|---|---|---|
| Codex app-server（JSON-RPC） | 001、005、006、011、012、018 | 已用 |
| Claude CLI stream-json（`-p --output-format stream-json`） | 005、006、007、018 | 已用 |
| Claude 双向 stream-json + `--permission-prompt-tool stdio` | 005、018 | [可写模式已启用](../../src/Core/LoomCore/Agents/AgentLaunch.swift#L35)，只读模式关闭提示 |
| Claude 官方 Agent SDK | 001、012、014 | — |
| ACP（Agent Client Protocol） | 001、003、005、008、010、011、015、018 | 已用（OpenCode、通用 ACP） |
| 进程内 SDK | 017（pi） | — |
| 单一 Agent 的服务 API | 013（OpenCode） | — |
| 在终端中运行原生界面 | 002、004、006、008、011、016、019（外部终端） | 已有（终端页） |

结论：**Codex app-server、Claude stream-json / SDK、ACP 是三条主流接入路线**，Loom 已全部覆盖。Loom 的 Claude 适配器在可写模式下通过标准输入输出接收审批。可以对照 005 和 018 检查请求取消与重复答复。

### 3.2 状态感知与审批（U4、U5）

| 技术 | 使用的产品 | Loom |
|---|---|---|
| Agent 协议事件 | 托管结构化会话的产品都用 | 已用 |
| Claude hooks，经 `--settings` 启动参数注入 | 004 | 已用 |
| hooks / 插件写入用户的 Agent 配置 | 002、004（部分 Agent）、009、019 | 不采用 |
| 终端转义序列上报（OSC） | 002（OSC 777）、Loom（OSC 7501） | 已用 |
| 本机 HTTP hook 服务 | 008 | 不采用 |
| hook → Unix socket 桥 | 019 | 可参考 |
| 抓屏推断 | 016 | 不采用 |

### 3.3 进程、传输与存储（U2、U6、U7、U8）

| 技术 | 使用的产品 | Loom |
|---|---|---|
| 本机常驻 daemon / 服务 | 001、005、011、012、013、014、015、017、018 | 已有（loomd） |
| 后台与 Agent 进程分离（升级不中断） | 008（pty-daemon 交接 fd）、011（独立 provider host） | 无 |
| Unix socket | 004、019 | 已用 |
| 本机 HTTP + WebSocket / SSE | 001、005、009、010、012、013、017、018 | — |
| SQLite | 001、002、003、005、007、008、011、012、015、018 | 已用 |
| 直接读取 Agent 的原生会话文件 | 007、012、018（导入）、019 | — |
| PTY | 004、008、011、012、018 | 已用 |
| tmux | 016、011（兜底） | — |
| libghostty | 004（另有 013 用其浏览器适配） | — |
| git worktree | 见 A01 | 无 |

### 3.4 客户端（U1）

| 技术 | 使用的产品 |
|---|---|
| Electron | 001、003、008、010、011、012（外壳）、013、014、015 |
| Tauri | 005（外壳）、007、014 |
| 原生 Swift | 004、018、019、Loom |
| 其他 | 002 Rust GPU UI；016 Go TUI；017 Electrobun；006 原生 iOS / Android |

TypeScript + Electron 占多数；原生 macOS 只有 cmux、Morph Code、Open Island 和 Loom。

## 4. 基础功能对照

✓ 具备 · 部分 · ✗ 不具备 · — 不适用（不托管 Agent）· ？ 未核实。

| 编号 | 产品 | B1 多 Agent | B2 会话 | B3 消息流 | B4 审批 | B5 并行 | B6 项目 | B7 模型 | B8 终端 |
|---|---|---|---|---|---|---|---|---|---|
| 001 | T3 Code | ✓ | ✓ | ✓ | ✓ 四档 | ✓ | ✓ | ✓ | ✓ |
| 002 | Warp | ✓ 自带 + CLI | ✓ | 部分（blocks） | 部分（自带 Agent） | ✓ | ✓ | ✓ | ✓ |
| 003 | AionUi | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ？ |
| 004 | cmux | ✓ 任意 CLI | 部分（恢复） | ✗ 原生界面 | 部分（Feed 与终端） | ✓ | ✓ | — | ✓ |
| 005 | Vibe Kanban | ✓ | ✓ | ✓ | ✓ 可选 | ✓ | ✓ | ？ | ✓ |
| 006 | Happy | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 部分（包装） |
| 007 | opcode | ✗ 仅 Claude | ✓ | ✓ | ✗ 跳过权限 | ✓ | ✓ | ✓ | ✗ |
| 008 | Paradev | ✓ 任意 CLI | ✓ | 部分 | 部分（Chat 与终端） | ✓ | ✓ | ？ | ✓ |
| 009 | Plannotator | — 评审层 | — | — | 部分（计划） | — | — | — | — |
| 010 | cc-haha | 部分 | ✓ | ✓ | ✓ 五档 | ✓ | ✓ | ✓ | ✓ |
| 011 | Agent Orchestrator | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 012 | CloudCLI | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 013 | OpenChamber | ✗ 仅 OpenCode | ✓ | ✓ | ✓ 三档 | ✓ | ✓ | ✓ | ✓ |
| 014 | HumanLayer | 部分（Claude、Codex） | ✓ | ✓ | ✓ 白名单 | ✓ | ✓ | ？ | ？ |
| 015 | Ekko Studio | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 016 | Claude Squad | ✓ 任意命令 | 部分 | ✗ | ✗ | ✓ | ✓ | — | ✓ tmux |
| 017 | ThinkRail | ✗ 仅 pi | ✓ | ✓ | ？ | ✓ | ✓ | ✓ | ✓ |
| 018 | Morph Code | ✓ | ✓ | ✓ | ✓ 三档 + 规则 | ✓ | ✓ | ✓ | ✓ |
| 019 | Open Island | ✓ 旁观 | 部分（发现） | ✗ | ✓ 浮层审批 | ✓ | — | — | ✗ 外部 |
| — | **Loom** | ✓ | ✓ | ✓ | ✓ 三档 | ✓ | ✓ | ✓ | ✓ |

Loom 的基础功能已经完整，差距都在附加功能。

## 5. 附加功能：哪些产品具备

数量是具备该功能的产品数（共 19 个）。

| 编码 | 附加功能 | 具备的产品 | 数量 | Loom |
|---|---|---|---|---|
| A01 | Worktree 隔离 | 001、005、008、010、011、012、013、014、016、017、018 | 11 | 无 |
| A02 | Diff 审阅与行评论回送 | 005、008、009、014；只看 diff：010、012、016、018 | 8 | 无 |
| A03 | 提交、推送与 PR | 001、005、008、011、012、013、016、017、018 | 9 | 无 |
| A04 | CI 与评审意见回送 Agent | 011、013 | 2 | 无 |
| A05 | AI 辅助评审 | 002（生成评审内容）、009（引导式评审）、011（评审 Agent）、013（Walkthrough）、017（评审他人 PR） | 5 | 无 |
| A06 | 回合中排队 / 引导 | 001、005、008、012、018 | 5 | 部分（loomd 下一轮排队，无引导） |
| A07 | 分叉、编辑早先消息 | 001、005、006、007、008、011、012、018 | 8 | 无 |
| A08 | 检查点与回退 | 001、007、010、018 | 4 | 无 |
| A09 | 侧问 | 012、018 | 2 | 无 |
| A10 | 计划评审 | 005（计划模式）、009 | 2 | 无 |
| A11 | 审批规则 | 001（推送 hook 每次确认、策略上限）、003（本会话始终允许）、014（白名单）、018（前缀白名单与规则） | 4 | 无 |
| A12 | 模型自动审核档 | 001、013 | 2 | 已有（自动审核） |
| A13 | 通知与注意力分级 | 004、005、006、008、011、012、013、019 | 8 | 已有（侧栏关注状态、系统通知内允许 / 拒绝、Dock 角标） |
| A14 | 用量与额度 | 001、002、007、010、013、014、015、017、019 | 9 | 部分（每回合 token、上下文、耗时与费用；无额度） |
| A15 | 错误归类与运行诊断 | 002（错误归类）、010（请求追踪）、012（认证状态）、019（hook 健康检查） | 4 | 已有（每回合失败分类、`agent doctor`） |
| A16 | 全局状态总览 | 002（Agent 管理视图）、004（标签元数据）、011（看板分道）、012（后台任务列表）、013（跨项目总览）、018（菜单栏）、019（刘海浮层） | 7 | 部分（菜单栏列出待处理会话与审批数） |
| A17 | 导入 / 发现原生 CLI 会话 | 007、012、018、019 | 4 | 无 |
| A18 | 全局搜索 | 010、015、017 | 3 | 无 |
| A19 | 项目知识与规格 | 007（CLAUDE.md 编辑）、013（笔记、待办、计划）、014（任务产物）、017（SPEC 图、产物目录） | 4 | 部分（Research 报告） |
| A20 | 后台升级或重启不中断 | 008（PTY fd 交接）、011（独立 provider host）、018（重启后自动续跑） | 3 | 部分（标为中断，下一回合续接） |
| A21 | Agent 休眠与恢复 | 004、011 | 2 | 部分（空闲 5 分钟回收进程） |
| A22 | 终端界面与结构化聊天切换 | 006、008、011 | 3 | 无（终端页与 Chat 分开） |
| A23 | 会话目标与自动继续 | 013；006 只显示 goal 状态 | 2 | 无 |
| A24 | 定时任务与事件自动化 | 001、002、003、004、008、009、010、011、012、013、014、015、018 | 13 | 无 |
| A25 | 多 Agent 编排、团队、工作流 | 001、002、003、004、010、011、013、014、015 | 9 | 无 |
| A26 | Agent 间消息 | 003（信箱）、004、015（群聊） | 3 | 无 |
| A27 | 多模型并跑 | 013（Multi-run + Fusion） | 1 | 无 |
| A28 | 把 App 能力开放给外部 Agent | 001（MCP）、004（CLI / socket）、005（MCP）、008（CLI / SDK / MCP）、009（MCP）、011（MCP） | 6 | 部分（`loom` CLI） |
| A29 | MCP 与技能管理 | 002、003、007、010、012、013 | 6 | 不采用（Chat 禁用 MCP） |
| A30 | 自定义 Agent、预设 | 007（CC Agents）、010（SubAgent）、016（Profiles） | 3 | 部分（Agent 设置） |
| A31 | 并发配置隔离与多账号 | 001（多个 `CLAUDE_CONFIG_DIR`）、015（按会话隔离配置目录） | 2 | 无 |
| A32 | 插件 / 扩展 | 003、008、012、015、017 | 5 | 无 |
| A33 | 远程、Web、手机访问 | 001、003、004、005、006、007、008、010、011、012、013、014、015、017 | 14 | 无 |
| A34 | IM 渠道 | 003、010、015 | 3 | 无 |
| A35 | 多人协作 | 001（Labs 访客）、006、014 | 3 | 无 |
| A36 | 内置浏览器与预览 | 003、004、005、008、010、011、012、013、015、018 | 10 | 无 |
| A37 | 项目脚本 | 004（`cmux.json`）、005、008、014 | 4 | 无 |
| A38 | 任务看板与任务模型 | 005（issue 看板）、014（任务 > 会话） | 2 | 部分（任务列表，一个任务可关联多个对话；无看板） |

最普遍的附加功能依次是：远程 / 手机访问（14）、Worktree（11）、内置浏览器（10）、PR、定时任务、用量（各 9）、Diff 审阅、通知（各 8）。前三者里，Worktree 与 Loom 的本机定位最契合；远程访问和浏览器暂不在 Loom 范围内。

## 6. 逐个产品的功能清单

每个产品先列底层，再列具备的基础功能，最后列附加功能及其实现方式。细节和源码链接见各篇笔记。

### 001 T3 Code

- **底层**：Electron / Web / 手机三端共用一个 Node 本机服务；Claude 用 Agent SDK，Codex 用 app-server，其余经各 provider 或 ACP。
- **基础功能**：B1–B8 全部具备；权限分四档（Supervised、Auto-accept edits、Auto、Full access）。
- **附加功能**：
  - A01 / A03：每个线程可用 worktree；一键提交、推送、开 PR。
  - A06：工作中发送时选择 Queue（服务端保存）或 Steer（注入当前回合）。
  - A07 / A08：编辑早先的提示，只回退对话或连同文件回退到检查点；换 provider 或 fork 时按 16000 token 预算转移历史。
  - A11：推送前若会执行 git hook，每次都要确认；管理策略可限制最高档位。
  - A12：Auto 档交给 provider 的自动审核。
  - A14、A24、A25：用量、定时任务、Labs 多阶段工作流。
  - A28：Claude Code、Codex 等外部 Agent 经 MCP 读线程、发消息。
  - A31：同一 Agent 用不同 `CLAUDE_CONFIG_DIR` 建多个实例。
  - A33、A35：局域网、Tailscale、手机端，离线排队；Labs 单线程访客协作。

### 002 Warp

- **底层**：Rust 自研 GPU 终端；第三方 CLI 在终端中运行，插件经 OSC 777 上报结构化事件。
- **基础功能**：B1、B2、B5–B8；B3 以命令块（blocks）为主；B4 用于自带 Agent。
- **附加功能**：
  - A05：生成代码评审内容和块标题。
  - A14：`warp_harness_usage` 解析 Claude、Codex 用量。
  - A15：额度、限额、密钥、登录错误单独提示。
  - A16：集中查看本机与云端 Agent 会话。
  - A24、A25：定时运行、云端编排与 Warp Factories。
  - A29：MCP、skills、规则统一管理。

### 003 AionUi

- **底层**：Electron 启动 AionCore（Rust）后端；外部 CLI 经 ACP，另有内置 Agent。
- **基础功能**：B1–B7；B8 未核实。
- **附加功能**：
  - A11：允许 / 本会话始终允许（同类型同对象）/ 拒绝；30 分钟未响应自动拒绝（PRD 标注尚未实现）。
  - A24：cron 定时任务。
  - A25 / A26：团队模式，Leader 经内置 Team MCP 委派给 Teammate，异步信箱共享结果。
  - A29、A32：统一 MCP 管理、扩展。
  - A33 / A34：WebUI；Telegram、飞书、钉钉、微信。
  - A36：生成文件的预览面板。

### 004 cmux

- **底层**：Swift + libghostty 原生终端；环境变量绑定 surface，Claude hooks 经 `--settings` 注入。
- **基础功能**：B1、B5、B6、B8；B2、B4 部分（会话恢复、Feed 与终端审批）；B3 不适用（原生界面）。
- **附加功能**：
  - A13：通知环与通知面板；按需要输入、权限、等待、完成、错误分类，识别否定句。
  - A16：竖向标签显示分支、PR、目录、端口、最新通知。
  - A21：空闲 Agent 超过上限时结束进程，回到标签时恢复。
  - A24：事件规则可触发通知、RPC、命令和 webhook。
  - A25 / A26：`cmux claude-teams`；`cmux agent message` 跨工作区发消息，标注来源，32 KiB 上限。
  - A28：CLI 与 socket API。
  - A33：SSH 工作区、云端工作区、iOS。
  - A36：可脚本化的内置浏览器。
  - A37：项目 `cmux.json` 自定义命令。

### 005 Vibe Kanban

- **底层**：Rust（Axum）本机服务 + React Web；Claude 双向 stream-json，Codex app-server，其他 ACP。
- **基础功能**：B1–B6、B8；审批可选，关闭时跳过权限。
- **附加功能**：
  - A01 / A37：每个 issue 一个工作区（分支、终端、dev server），带 setup、cleanup 脚本。
  - A02 / A03：实时 diff 与行内评论回送；AI 写 PR 描述、监视 PR。
  - A06：排队消息。
  - A07：`--resume-session-at` 回到指定消息继续。
  - A10：Claude 计划模式。
  - A13：通知服务。
  - A28：MCP 服务让外部 Agent 操作看板。
  - A33：云端中继。
  - A36：带 devtools 的预览浏览器。
  - A38：issue 看板驱动工作区。

### 006 Happy

- **底层**：`happy claude` / `happy codex` 包装原生 CLI；Claude 在终端原生界面与 SDK 驱动之间切换，Codex 走 app-server；端到端加密中继。
- **基础功能**：B1–B7；B8 部分（包装终端）；统一权限类型有 8 种，Claude 映射后保留 5 种。
- **附加功能**：
  - A07：Codex 线程分叉。
  - A13：APNs / FCM 推送。
  - A22：local ↔ remote 循环，同一会话在终端与手机之间交接。
  - A23：读取 Claude 的 goal 状态。
  - A33 / A35：手机端，多人观看与操控同一会话。

### 007 opcode

- **底层**：Tauri 2，每次发送启动 `claude -p` stream-json 子进程；直接读 `~/.claude/projects/`。
- **基础功能**：B2、B3、B5–B7；只支持 Claude；固定跳过权限，没有审批。
- **附加功能**：
  - A07 / A08：任意消息处建检查点，形成树，可恢复、分叉、比较。实现方式是复制全部文件，大仓库代价高。
  - A14：按模型、项目、日期汇总用量与花费。
  - A17：浏览 Claude 已有的全部会话并续聊。
  - A19：编辑 CLAUDE.md。
  - A29：MCP 管理、slash 命令管理。
  - A30：自定义 Agent（提示、模型、权限），可导入导出。
  - A33：可选 Web 模式。

### 008 Paradev

- **底层**：Electron + host-service + pty-daemon；终端用 PTY 和 HTTP hook，支持的 CLI 还可以切到 ACP Chat。
- **基础功能**：B1、B2、B5、B6、B8；B3、B4 部分。
- **附加功能**：
  - A01 / A02 / A03：每任务一个 worktree；diff 查看、评论、编辑，选中行发给 Agent；PR 检查与合并。
  - A06 / A07 / A22：受支持的 CLI 可切换到 Chat，运行时引导或排队，分叉原生会话或交给另一 Agent 接续。
  - A13：侧栏状态、完成提示音、Dock 角标。
  - A20：升级时把 PTY master fd 交给新 daemon，终端不中断。
  - A24：定时或事件触发的自动化。
  - A28：`paradev` CLI / SDK / MCP 可建工作区、启动 Agent、读终端。
  - A32、A33、A36、A37：插件、云端与手机、内置浏览器、终端脚本。

### 009 Plannotator

- **底层**：不托管 Agent；Claude 插件中的 `PermissionRequest` hook 拦截 `ExitPlanMode`，打开本地评审页并阻塞等待。
- **基础功能**：不适用；B4 只覆盖计划审批。
- **附加功能**：
  - A02：本地改动或远程 PR 的行评论、建议代码，回送 Agent；支持 Git、jj、GitButler、Perforce、GitHub、GitLab。
  - A05：引导式评审，按「核心、影响、胶水」分章节。
  - A10：计划批注后批准或退回。
  - A24：Inbox Routines 在指定机器定时运行，历史聚合到同一线程。
  - A28：Inbox 经 MCP 接入其他 Agent。

### 010 cc-haha

- **底层**：自身就是一个终端 Agent（代码来源存疑）；Bun 服务 + Electron；Antigravity 经 ACP。
- **基础功能**：B2–B8；B1 部分；权限五档。
- **附加功能**：
  - A01：新会话选择当前工作树或隔离 worktree。
  - A02 / A08：逐文件 diff，整轮撤销。
  - A14、A15：本机 token 趋势；每回合请求状态与耗时追踪，会话活动面板。
  - A18：Cmd+K 全文搜索。
  - A24、A25、A29、A30：定时任务；Agent Teams、Workflow；MCP 与技能市场；SubAgent 管理。
  - A33、A34、A36：手机与 H5；8 个 IM 平台；内置浏览器。

### 011 Agent Orchestrator

- **底层**：Go daemon；TUI 模式在 PTY 中运行原生 CLI，Chat 模式经 Codex app-server 或 ACP；每个 Chat 会话一个独立的 provider host。
- **基础功能**：B1–B8 全部具备。
- **附加功能**：
  - A01 / A03 / A04：每个 worker 一个 worktree；CI 失败、评审意见、冲突回送对应 worker。
  - A05：评审 Agent 先读 PR。
  - A07：Claude 会话分叉。
  - A16：会话按状态、PR、CI 自动分道，需要人的排最前。
  - A20：provider host 独立于 daemon，重启和升级不中断回合。
  - A21：满足条件时停止空闲 Chat 的 provider host，打开时唤醒。
  - A22：同一会话在 TUI 与 Chat 间持久化交接。
  - A24、A25：定时与事件触发，主 Agent 规划并启动 worker。
  - A28、A33、A36：MCP 服务；手机推送与审批；每个 worker 一个浏览器。

### 012 CloudCLI

- **底层**：Node 服务 + React Web；Claude 用 Agent SDK，Codex 用 app-server；provider 按能力切面组合，缺某个能力就隐藏对应入口。
- **基础功能**：B1–B8 全部具备。
- **附加功能**：
  - A01 / A02 / A03：worktree 管理；git 面板（diff、暂存、提交、AI 提交信息、分支、推拉）。
  - A06：把消息投递进运行中的回合，不支持时改为新回合。
  - A07：把对话截到某条消息，生成新的原生会话。
  - A09：回合进行中另开分叉提问。
  - A13：桌面通知与 webhook。
  - A15：显示各 CLI 的认证状态。
  - A16：后台任务列表。
  - A17：同步 Claude、Codex、Cursor、OpenCode 的全部原生会话。
  - A24：预约发送消息。
  - A29、A32、A33：MCP / Skills 管理；插件；Web 与手机。

### 013 OpenChamber

- **底层**：建在 OpenCode 服务之上，只支持 OpenCode；Bun 服务，默认只监听 127.0.0.1。
- **基础功能**：B2–B8；B1 只有 OpenCode（模型可多选）；权限三档。
- **附加功能**：
  - A01 / A03 / A04：worktree 会话（可自定义创建命令）；从 issue / PR 开会话，回送失败检查与评审意见。
  - A05：Changes Walkthrough，只标关注点、不下结论。
  - A12：Safety net 档由模型审核常规操作。
  - A14 / A16：各 provider 用量与额度；跨项目状态总览。
  - A19：项目笔记、待办、计划，钉住的笔记加入上下文。
  - A23：Session Goals，每回合后由小模型判断继续、完成或卡住，有预算与次数上限。
  - A24、A25、A27：定时任务、脚本工作流；同一提示发给最多 5 个模型，再合并结果。
  - A33、A36：多端继续；预览与元素拾取。

### 014 HumanLayer

- **底层**：本机或远程 daemon + 云端 API；Claude 用 Agent SDK 并挂载自己的 MCP 与 hooks，Codex 用自建执行器。托管云服务停止接收新组织。
- **基础功能**：B2–B6；B1 部分（Claude、Codex）；B7、B8 未核实。
- **附加功能**：
  - A01 / A37：多仓库 worktree，新 worktree 自动运行 setup、复制 `.env`。
  - A02：全屏 diff，评论回送。
  - A11：产物目录读写、特定命令前缀自动放行。
  - A14：token 统计。
  - A19 / A25 / A38：任务 > 会话两层模型，RPI 工作流，任务产物可评论。
  - A24：`humanlayer automation run` 在 CI 中运行会话。
  - A33 / A35：远程 daemon、Web、手机；多人同时输入。

### 015 Ekko Studio

- **底层**：Node 服务 + Socket.IO；每个 Agent 一个适配目录，公共 ACP。
- **基础功能**：B1–B8 全部具备。
- **附加功能**：
  - A14：每回合 token、缓存命中、费用、速度。
  - A18：Ctrl+K 搜索本地会话。
  - A24、A25、A26：计划任务；可视化工作流（条件、循环、审批关口）；多个 Agent 的群聊。
  - A31：scoped 模式为每个会话设置独立配置目录，并发会话互不覆盖模型设置。
  - A32、A33、A34、A36：插件中心；Web 与手机；10 个 IM 平台；生成文件预览。

### 016 Claude Squad

- **底层**：Go TUI；每个实例一个 tmux 会话加一个 worktree；抓屏判断状态。
- **基础功能**：B1、B5、B6、B8；没有结构化消息和审批（可开 AutoYes 自动回车）。
- **附加功能**：
  - A01：worktree 集中存放，记录 base commit；暂停时提交并移除 worktree、保留分支，恢复时重建。
  - A02：预览与 diff 双标签（无评论）。
  - A03：一键提交并推送。
  - A30：多套启动命令（Profiles）。

### 017 ThinkRail

- **底层**：Bun engine host 进程内运行 pi；类型化协议包是客户端与 host 唯一的耦合点；Electrobun WebView。
- **基础功能**：B2、B3、B5–B8；只支持 pi；B4 未核实。
- **附加功能**：
  - A01：worktree 工作区在 PR 合并、关闭或静默一周后「沉降」，再次使用时恢复。
  - A03 / A05：分支与 PR 状态、生成 PR 描述、看 CI；评审他人 PR。
  - A14：Insights 分析过往会话。
  - A18：⌘K 搜索聊天、工作区、文件、规格、计划。
  - A19：`SPEC.md` 规格图由 Agent 维护；产物写入 `.thinkrail/context/`。
  - A32、A33：扩展系统；经 Tailscale 用手机访问。

### 018 Morph Code

- **底层**：SwiftUI + Go daemon（HTTP + SSE）；Claude stream-json 按需切换双向审批，Codex app-server，Antigravity ACP。
- **基础功能**：B1–B8 全部具备；Plan / Default / Full Access 三档。
- **附加功能**：
  - A01 / A02 / A03：多 worktree 并行；hunk diff、暂存与撤销 hunk、提交、PR 检查。
  - A06：排队托盘；`steer` 接口经 stdin 送进运行中的 Claude 回合。
  - A07：原生 fork（Claude `--fork-session`、Codex、Antigravity）。
  - A08：每回合 git 快照存在 daemon 私有对象库，不写用户仓库，有大小与数量上限。
  - A09：Side Chat，只读、带有限的父回合进度，不回写父线程。
  - A11：命令前缀白名单，Allow / Ask / Deny 规则。
  - A16：菜单栏状态。
  - A17：导入本机 Claude Code、Codex 会话。
  - A20：优雅退出时暂停回合；新 daemon 自动续跑，崩溃续跑有次数上限。
  - A24、A36：RRULE 定时任务；WKWebView 预览与元素拾取。

### 019 Open Island

- **底层**：不托管 Agent；Agent 的 hooks 调用小 CLI，经 Unix socket 把事件送进 App；App 未运行时 hook 静默放行。
- **基础功能**：B1（旁观）、B4（浮层审批）、B5；B2 只发现会话。
- **附加功能**：
  - A13：浮层审批与提问，提示音，子 Agent 生命周期。
  - A14：Claude、Codex 额度与用量。
  - A15：检查 hook 路径是否过期、与其他工具的 hook 是否冲突。
  - A16：刘海浮层列出全部会话。
  - A17：从会话文件和进程发现外部会话。
  - 另有：一键跳回原终端标签或 IDE（按终端分别实现）。

### Loom（对照）

- **底层**：SwiftUI + `loom` CLI，经 Unix socket 连接 loomd；SQLite；Codex app-server、Claude stream-json、OpenCode ACP / run、通用 ACP；终端页用 PTY 与 OSC 7501。
- **基础功能**：B1–B8 全部具备；问我 / 自动审核 / 全部授权三档。
- **附加功能**：A12（自动审核）、A13（通知与关注状态）、A15（失败分类与 `agent doctor`）；部分具备 A06（下一轮排队）、A14（每回合用量）、A16（菜单栏）、A19（Research 报告）、A20（重启后续接）、A21（空闲回收）、A28（CLI）、A30（Agent 设置）。另有只读 Research 模式与源码引用校验，19 个产品中没有同类功能。

## 7. 各产品独有或少见的功能

只有一两个产品具备、值得单独记住的功能：

| 功能 | 产品 | 要点 |
|---|---|---|
| 子 Agent 审批显示在父对话 | 001 T3 Code | 标出子 Agent 名称 |
| 跨 provider 交接历史预算 | 001 T3 Code | 保留原始请求与最近回合，默认 16000 token |
| 结构化 CLI Agent 协议 | 002 Warp | OSC 777，带版本号与环境变量协商 |
| 命令块（blocks） | 002 Warp | 每条命令及输出可选中、分享、作为上下文 |
| 办公文档助手 | 003 AionUi | PPT、Word、Excel 生成 |
| 通知否定句识别 | 004 cmux | 「没有失败」不算失败 |
| 停止时提醒提交 | 005 Vibe Kanban | Stop hook 检查未提交改动 |
| 端到端加密跨设备 | 006 Happy | 中继只存密文 |
| PTY fd 交接 | 008 Paradev | 升级 daemon 终端不断 |
| 计划批注、Inbox | 009 Plannotator | 非阻塞的待回复列表 |
| 显示状态由事实推导 | 011 Agent Orchestrator | 状态不落库，读取时计算 |
| 能力切面 provider 接口 | 012 CloudCLI | 缺能力即隐藏入口 |
| Session Goals、Multi-run、Fusion | 013 OpenChamber | 自动继续与多模型对比 |
| 任务 > 会话、RPI 工作流 | 014 HumanLayer | 阶段产物可评审 |
| 群聊与可视化工作流 | 015 Ekko Studio | 多个 Agent 同处一个房间 |
| 暂停释放 worktree | 016 Claude Squad | 保留分支、节省磁盘 |
| worktree 沉降、SPEC 图 | 017 ThinkRail | 按 PR 状态与静默时长收起 |
| 私有对象库检查点、Side Chat | 018 Morph Code | 不碰用户仓库 |
| 跳回原终端 | 019 Open Island | 支持十多种终端 |
| 只读 Research 与源码引用校验 | Loom | 19 个产品中没有同类功能 |

对 Loom 的取舍建议见 [ADE 产品调研 · 对 Loom 的启示](ade-products.md#对-loom-的启示)。
