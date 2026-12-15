# Harness 功能报告

> 2026-12-14 补查　[逐款功能、架构与资料范围](products.md) · [按主题查原文](sources.html) · [开发参考](README.md)。沿用初查的产品样本与星数，已核实的功能项按新证据更新。

2026-12-10。基于 [Harness 调研](harness-products.md) 中 19 个项目的笔记整理。笔记按 GitHub 星数从高到低编号为 001–019，放在 [harness/](harness/) 下。

阅读说明：

- **harness** 在此指 Agent 本身：拥有模型调用循环、工具、权限和会话的那一层（Codex、OpenCode、pi 等）。[ADE](ade-feature-report.md) 是托管 harness 的外壳；Loom 属于 ADE，它通过各 harness 对外的接口驱动它们。
- 「具备」以笔记中读到的 README、文档或源码为准，每项可在对应笔记找到出处。没列出某个产品，只表示调研中没有看到。
- 分支或二次封装的产品（013 oh-my-pi 基于 005 pi，017 Kilo 基于 003 OpenCode，009 OmO 基于 pi 的分支）只计它们自己文档里写明的功能，继承来的不重复计数。
- 编码加 `H` 前缀，与 ADE 报告的 U / B / A 编码区分。每节最后一列给出 Loom 的现状。

## 目录

1. [功能分层与编码](#1-功能分层与编码)
2. [各 harness 的底层与对外接口](#2-各-harness-的底层与对外接口)
3. [宿主接入路线：Loom 能怎样驱动它们](#3-宿主接入路线loom-能怎样驱动它们)
4. [基础功能对照](#4-基础功能对照)
5. [附加功能：哪些 harness 具备](#5-附加功能哪些-harness-具备)
6. [逐个 harness 的功能清单](#6-逐个-harness-的功能清单)
7. [独有或少见的功能](#7-独有或少见的功能)
8. [趋势](#8-趋势)

## 1. 功能分层与编码

### 1.1 底层（HU）

| 编码 | 底层 | 说明 |
|---|---|---|
| HU1 | 语言与分发 | Rust / Go 单二进制，或 Node / Python 包 |
| HU2 | 核心架构 | 单进程；客户端-服务端；可嵌入的库 |
| HU3 | 模型层 | 多 provider 抽象、订阅登录、路由与回退 |
| HU4 | 工具执行与隔离 | OS 沙箱（Seatbelt、bubblewrap）、容器、无隔离 |
| HU5 | 会话存储 | JSONL、会话树、SQLite |
| HU6 | 前端形态 | TUI、IDE、桌面、Web、IM |
| HU7 | 对外接口 | 宿主怎样驱动它：流式 JSON、stdio JSON-RPC、ACP、HTTP API、SDK |

### 1.2 基础功能（HB）

一个编码 harness 的最低要求。

| 编码 | 基础功能 |
|---|---|
| HB1 | 文件读写与编辑 |
| HB2 | Shell 执行 |
| HB3 | 代码检索 |
| HB4 | 权限与审批档位 |
| HB5 | 会话续接与历史 |
| HB6 | 上下文压缩 |
| HB7 | 多模型 / 多 provider |
| HB8 | 项目指令文件（`AGENTS.md` 等） |
| HB9 | 非交互模式 |
| HB10 | MCP 客户端 |

### 1.3 附加功能（HA）

| 分组 | 编码与功能 |
|---|---|
| 能力与工具 | HA01 子 Agent · HA02 计划模式 · HA03 待办清单 · HA04 网页搜索与抓取 · HA05 多模态输入 · HA06 LSP · HA07 代码库地图或索引 · HA08 浏览器与电脑操控 · HA09 Code mode（模型写脚本批量调用工具） |
| 回合与会话 | HA10 回合中引导 / 排队 · HA11 检查点与撤销 · HA12 分叉、会话树、改写早先回合 · HA13 目标与自动继续 · HA14 持久记忆 · HA15 导入其他 Agent 的会话或配置 |
| 扩展 | HA16 Hooks · HA17 Skills · HA18 自定义命令、提示模板 · HA19 自定义 Agent、模式 · HA20 插件、扩展包 |
| 安全 | HA21 审批规则 · HA22 OS 沙箱或执行环境隔离 · HA23 模型审核或旁路审查模型 · HA24 项目信任 |
| 宿主接入 | HA25 流式 JSON 输出 · HA26 stdio / socket 上的 JSON-RPC 或 JSONL 协议 · HA27 ACP 服务端 · HA28 HTTP / WebSocket 服务 API · HA29 SDK 或库 · HA30 作为 MCP 服务端 |
| 编排与自动化 | HA31 多 Agent 团队、工作流 · HA32 多模型并跑对比 · HA33 Git worktree · HA34 代码评审 · HA35 定时任务 · HA36 IM 渠道 · HA37 CI / GitHub 集成 |
| 运维与其他 | HA38 用量与成本 · HA39 遥测 / 追踪 · HA40 模型路由与回退 · HA41 远程或云端执行 · HA42 IDE 集成 · HA43 会话共享与协作 · HA44 语音 |

## 2. 各 harness 的底层与对外接口

| 编号 | harness | 语言（HU1） | 架构（HU2） | 隔离（HU4） | 存储（HU5） | 对外接口（HU7） |
|---|---|---|---|---|---|---|
| 001 | [OpenClaw](harness/001-openclaw.md) | TypeScript | Gateway 常驻 + 多客户端；运行时可换（自带、Codex、Claude CLI 等） | 默认宿主执行，可配沙箱 | 按 Agent 存 SQLite | Gateway RPC；`mcp serve`；外部 harness 经 ACP |
| 002 | [Hermes Agent](harness/002-hermes-agent.md) | Python | Agent 循环 + 消息 gateway | 出网隔离、密钥源插件 | SQLite | ACP；TUI gateway JSON-RPC；OpenAI 兼容 HTTP |
| 003 | [OpenCode](harness/003-opencode.md) | TypeScript | 客户端-服务端（可装后台服务） | 权限规则 | SQLite | HTTP API + SDK；ACP；`run --format json` |
| 004 | [Codex](harness/004-codex.md) | Rust | core + app-server | Seatbelt / bwrap + seccomp / Windows 沙箱 | JSONL rollout + SQLite 路径指针 | app-server JSON-RPC；`exec --json`；`mcp-server` |
| 005 | [pi](harness/005-pi.md) | TypeScript | 单进程，各模式共用 | 无内置权限；建议微虚机或容器 | JSONL 会话树 | JSON；RPC（JSONL）；进程内 SDK |
| 006 | [Gemini CLI](harness/006-gemini-cli.md) | TypeScript | CLI + core | Seatbelt / 容器；受信任文件夹 | JSONL | headless JSON / stream-json；ACP |
| 007 | [OpenHands](harness/007-openhands.md) | Python + TS | Agent Server + Web（已成 ADE） | 无沙箱或 Docker / K8s | SDK 状态与事件 JSON | REST；SDK |
| 008 | [Cline](harness/008-cline.md) | TypeScript | 共享内核 + 多外壳 | 审批 | SQLite | `--json`（NDJSON）；`--acp`；SDK |
| 009 | [OmO](harness/009-oh-my-openagent.md) | TypeScript | senpi（pi 分支）+ daemon | 桌面脚本可选 QuickJS | senpi JSONL | JSON、remote SDK |
| 010 | [goose](harness/010-goose.md) | Rust | 桌面 ↔ `goose serve` 用 ACP | 工具权限、注入检测 | SQLite | ACP；oi-kit 库 |
| 011 | [Aider](harness/011-aider.md) | Python | 单进程 | 无 | Markdown 历史 | 命令行参数 |
| 012 | [Codewhale](harness/012-codewhale.md) | Rust | 单引擎多入口 | Seatbelt / bwrap，挡凭据路径 | SQLite 元数据、审批 JSONL | `exec`；HTTP Runtime API；ACP |
| 013 | [oh-my-pi](harness/013-oh-my-pi.md) | TS + Rust | 继承 pi | 审批 | JSONL 会话树 | RPC；ACP；SDK |
| 014 | [Deep Agents](harness/014-deepagents.md) | Python | LangGraph + middleware | 可插拔沙箱后端 | LangGraph 状态 | 库；ACP |
| 015 | [Qwen Code](harness/015-qwen-code.md) | TypeScript | CLI + 实验 daemon | 沙箱 | 本地 JSONL | `-p`、`--acp`、SDK（TS / Py / Java）、`serve`（HTTP + SSE） |
| 016 | [Crush](harness/016-crush.md) | Go | 本地模式或 `crush server` | 权限规则 | 会话数据库 | HTTP API；`crush run` |
| 017 | [Kilo Code](harness/017-kilocode.md) | TypeScript | OpenCode 分支 | Seatbelt / bubblewrap 后端 | 继承 OpenCode | `kilo acp`、Kilo SDK |
| 018 | [mini-swe-agent](harness/018-mini-swe-agent.md) | Python | 约 100 行单循环 | 可换执行环境（容器、bwrap） | 轨迹文件 | Python 库 |
| 019 | [Kimi Code](harness/019-kimi-code.md) | TypeScript（单二进制） | CLI + 本机 Web | 三档权限，无 OS 沙箱 | 本机会话 | `-p --output-format stream-json`；ACP |
| — | **Loom** | Swift | SwiftUI / CLI + loomd | 交给各 Agent | SQLite | Unix socket JSON-RPC |

## 3. 宿主接入路线：Loom 能怎样驱动它们

Loom 现有四条路线：Codex app-server、Claude stream-json、OpenCode（ACP 或 `run`）、通用 ACP。下表把 19 个 harness 归到这些路线上。

| 路线 | harness | Loom |
|---|---|---|
| 专有 JSON-RPC（app-server 类） | 004 Codex（已用）；012 Codewhale 的 HTTP Runtime API；002 Hermes 的 TUI gateway；005 / 013 的 RPC 模式 | Codex 已接入 |
| Claude 风格流式 JSON | 019 Kimi（参数名相同，事件格式待核）；006 Gemini、008 Cline 有各自的 JSON 流 | Claude 已接入 |
| **ACP 服务端** | 002、003、006、008、010、012、013、014、015、017、019 | 11 个项目有 ACP 服务入口，命令与能力按安装版本验证 |
| HTTP 服务 API | 003、012、015、016；001 的 Gateway | 不采用（Loom 不另开网络端口） |
| 只有库 / 不适合托管 | 007（已是 ADE）、011（维护放缓）、014 库、018 评测基线 | — |

结论：**ACP 已成为 harness 对外的最大公约数**。Loom 不需要逐个写适配器，重点是让通用 ACP 适配器处理好各家的差异（会话恢复、分叉、权限请求、模型列表），并为常见 harness 预置启动命令。

## 4. 基础功能对照

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实 · 继承 = 来自底座、未单独核实。

| 编号 | harness | HB1 文件 | HB2 Shell | HB3 检索 | HB4 审批 | HB5 会话 | HB6 压缩 | HB7 多模型 | HB8 指令文件 | HB9 非交互 | HB10 MCP |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 001 | OpenClaw | ✓ | ✓ | ？ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 002 | Hermes Agent | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 003 | OpenCode | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 004 | Codex | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 部分 | ✓ | ✓ | ✓ |
| 005 | pi | ✓ | ✓ | ✓ | ✗ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 006 | Gemini CLI | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 部分 | ✓ | ✓ | ✓ |
| 007 | OpenHands（SDK） | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 008 | Cline | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 009 | OmO | 继承 | 继承 | 继承 | 继承 | 继承 | 继承 | ✓ | 继承 | 继承 | ✓ |
| 010 | goose | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 011 | Aider | ✓ | 部分 | 部分 | 部分 | 部分 | 部分 | ✓ | 部分 | ✓ | ✗ |
| 012 | Codewhale | ✓ | ✓ | ✓ | ✓ 五档 | ✓ | ？ | ✓ | ？ | ✓ | ✓ |
| 013 | oh-my-pi | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 014 | Deep Agents | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ？ | ✓ | ✓ |
| 015 | Qwen Code | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 016 | Crush | ✓ | ✓ | ✓ | ✓ | ✓ | ？ | ✓ | ✓ | ✓ | ✓ |
| 017 | Kilo Code | 继承 | 继承 | 继承 | 继承 | 继承 | 继承 | ✓ | 继承 | ✓ | 继承 |
| 018 | mini-swe-agent | 部分 | ✓ | 部分 | 部分 | ✗ | ✗ | ✓ | ✗ | ✓ | ✗ |
| 019 | Kimi Code | ✓ | ✓ | ✓ | ✓ 三档 | ✓ | ✓ | 部分 | ？ | ✓ | ✓ |

基础功能已经高度同质化。值得注意的例外：pi 刻意没有权限系统；Aider 与 mini-swe-agent 不走通用工具调用。

## 5. 附加功能：哪些 harness 具备

数量是具备该功能的 harness 数（共 19 个）；「部分」单独标出，不计入数量。

| 编码 | 附加功能 | 具备的 harness | 数量 | Loom |
|---|---|---|---|---|
| HA01 | 子 Agent | 001、002、003、006、008、009、010、012、013、014、015、019 | 12 | — 交给 Agent |
| HA02 | 计划模式 | 003、004、006、008、009、012、015、017、019 | 9 | 部分（只读 Research） |
| HA03 | 待办清单 | 006（多数都有，只在此单独核实） | 1 | — |
| HA04 | 网页搜索与抓取 | 001、002、003、006、011、013 | 6 | — |
| HA05 | 多模态输入 | 001、002、003、011、019 | 5 | ？对照 |
| HA06 | LSP | 002、012、013、015、016 | 5 | — |
| HA07 | 代码库地图或索引 | 010、011、017 | 3 | — |
| HA08 | 浏览器与电脑操控 | 001、002、003、008、009、013、015 | 7 | 不适用 |
| HA09 | Code mode | 001、002、003、004、005、009、010、012、013 | 9 | — |
| HA10 | 回合中引导 / 排队 | 001、004、005、006、013 | 5 | 部分（loomd 下一轮排队；未接 `turn/steer` 与原生队列） |
| HA11 | 检查点与撤销 | 002、003、004、006、008、011、012 | 7 | 无 |
| HA12 | 分叉、会话树、改写早先回合 | 002、004、005、019 | 4 | 无 |
| HA13 | 目标与自动继续 | 001、004、012、015 | 4 | 无 |
| HA14 | 持久记忆 | 001、002、004、009、012、013、014、015、017 | 9 | 不适用 |
| HA15 | 导入其他 Agent | 002（OpenClaw）、009（OpenCode 版）、019（Claude Code、Codex 会话） | 3 | 无 |
| HA16 | Hooks | 002、004、005（扩展事件）、006、008、010、012、014、015、016、019 | 11 | 部分（Claude hooks 经启动参数注入，只用于终端页） |
| HA17 | Skills | 001、002、003、004、005、006、008、010、012、014、015、016、019 | 13 | — 交给 Agent |
| HA18 | 自定义命令、提示模板 | 003、005、006、010、016 | 5 | — |
| HA19 | 自定义 Agent、模式 | 002、003、010、017、019 | 5 | 部分（Agent 设置） |
| HA20 | 插件、扩展包 | 001、002、003、004、005、006、008、010、012、014、016、019 | 12 | Codex 插件已关闭 |
| HA21 | 审批规则 | 001、003、004、006、010、012、016 | 7 | 无 |
| HA22 | OS 沙箱 | 004、006、012、015；部分：010、014、018 | 4 | — 交给 Agent |
| HA23 | 模型审核 / 旁路模型 | 001、004、012；部分：009、013 | 3 | 已有（自动审核） |
| HA24 | 项目信任 | 004、005、006 | 3 | — |
| HA25 | 流式 JSON 输出 | 003、004、005、006、008、012、019 | 7 | 已用（Claude、OpenCode run） |
| HA26 | JSON-RPC / JSONL 协议 | 002、004、005、013 | 4 | 已用（Codex） |
| HA27 | ACP 服务端 | 002、003、006、008、010、012、013、014、015、017、019 | 11 | 已用（通用 ACP） |
| HA28 | HTTP 服务 API | 001、002、003、007、012、015、016 | 7 | 不采用 |
| HA29 | SDK 或库 | 003、005、007、008、010、013、014、015、018 | 9 | — |
| HA30 | 作为 MCP 服务端 | 001、004 | 2 | — |
| HA31 | 多 Agent 团队、工作流 | 001、004、008、009、012、013、015、019 | 8 | 无 |
| HA32 | 多模型并跑对比 | 002、015 | 2 | 无 |
| HA33 | Git worktree | 001、002、003、006、013、015、019；部分：004 | 7 | 无 |
| HA34 | 代码评审 | 004、012、013、017、019 | 5 | 无 |
| HA35 | 定时任务 | 001、002、007、008、015；部分：014 | 5 | 无 |
| HA36 | IM 渠道 | 001、002、008、015；部分：014 | 4 | 不适用 |
| HA37 | CI / GitHub 集成 | 003、007、012、017 | 4 | 无 |
| HA38 | 用量与成本 | 001、003、004、012、014 | 5 | 已有（每回合 token、上下文与费用） |
| HA39 | 遥测 / 追踪 | 004、006、008、012、014、016 | 6 | — |
| HA40 | 模型路由与回退 | 001、002、006、011、012、013 | 6 | — |
| HA41 | 远程或云端执行 | 003、004、007、010、017、019 | 6 | 不适用（当前） |
| HA42 | IDE 集成 | 006、008、011、017 | 4 | 不适用 |
| HA43 | 会话共享与协作 | 013、016 | 2 | 部分（App 与 CLI 共用会话） |
| HA44 | 语音 | 001、002、004、011、012、015 | 6 | 不适用 |

最普遍的附加功能：Skills（13）、子 Agent 与插件（各 12）、Hooks（11）、ACP 服务端（11）、计划模式、Code mode、记忆、SDK（各 9）。这些大多是 harness 内部能力，Loom 不需要重做；对 Loom 有意义的是第 3 节的接入路线，以及下一层的回合控制（HA10–HA13）、审批规则（HA21）和用量（HA38）。

## 6. 逐个 harness 的功能清单

只列各自最有辨识度的部分，细节与出处见笔记。

### 001 OpenClaw

- **底层**：个人助理 Gateway；provider / model / runtime / channel 四层；Codex 走原生 app-server 插件，其他外部 harness 走 ACP。
- **附加**：steer 模式下串行工具调用的跳过规则；子 Agent、swarm、目标、记忆、自动审核、托管 worktree、20 多个 IM 渠道、`openclaw mcp serve`。

### 002 Hermes Agent

- **底层**：Python；SQLite；三种对外协议（ACP、gateway JSON-RPC、OpenAI 兼容 HTTP）。
- **附加**：自学习技能；改写早先回合需分级确认；`delegate_task` 子 Agent；`execute_code`；检查点 `/rollback`；cron；mixture-of-agents；从 OpenClaw 迁移。

### 003 OpenCode

- **底层**：服务优先，TUI、桌面、Web 都是客户端；HTTP API + SDK、ACP、`run --format json`。
- **附加**：有序权限规则（最后匹配生效）；每步前后尝试快照，`/undo` 暂存撤销时即写回可恢复文件并把提示放回输入框；Markdown 定义 Agent；Claude Agent 桥接；worktree、Execute、浏览器工具。

### 004 Codex

- **底层**：Rust；三平台 OS 沙箱；app-server JSON-RPC。
- **附加**：`turn/steer`、实验队列 `thread/queue/*`、`thread/fork`、`thread/revert`（仅分页对话历史）、`thread/goal/*`、`review/start`、`turn/diff/updated`、token 与额度通知；Starlark execpolicy（规则带 match 测试）；Guardian 审核；记忆、hooks、技能、插件、云任务、实时语音。

### 005 pi

- **底层**：最小 harness；JSONL 会话树；JSON、RPC、SDK；无权限系统。
- **附加**：steering 与 follow-up 两种中途消息；会话分支、fork、clone；扩展事件与包；固定小节的压缩摘要；项目信任。

### 006 Gemini CLI

- **底层**：TypeScript；Seatbelt / 容器沙箱；ACP 与 headless。
- **附加**：子 Agent（含远程）、计划模式、模型引导、检查点与 rewind、策略引擎、受信任文件夹、扩展、hooks、技能、IDE companion。个人用户已迁往 Antigravity CLI。

### 007 OpenHands

- **底层**：主仓库已成 Agent Canvas（ADE）；Agent 在 Software Agent SDK；REST 与 SDK。
- **附加**：多后端切换；自动化；把外部 ACP Agent 当作可选 Agent。

### 008 Cline

- **底层**：一个内核，SDK、CLI、VS Code、JetBrains、桌面五种外壳；`--json`、`--acp`。
- **附加**：Plan / Act；检查点；子 Agent 与 Agent 团队；定时；IM 连接器；看板。

### 009 OmO

- **底层**：独立 `omo`，运行在 senpi（pi 分支）上；另有 OpenCode 版、Codex 版。SUL-1.0 许可。
- **附加**：`ulw` / `mass ulw` 编排；Kibitzer 旁路小模型与 git 化记忆；按任务类型选模型；访谈式计划。

### 010 goose

- **底层**：oi-kit Rust 组件 + goose；桌面与 `goose serve` 之间用 ACP；ACP provider 反向使用 Claude Code、Codex。
- **附加**：Recipes；扩展即 MCP；code mode；提示注入检测；远程 serve。

### 011 Aider

- **底层**：Python 单进程；编辑格式，非工具调用；近 7 个月无提交。
- **附加**：仓库地图；自动提交与 `/undo`；architect / editor 双模型；watch 模式。

### 012 Codewhale（原 DeepSeek-TUI）

- **底层**：Rust；Seatbelt / bwrap 且挡凭据路径；`exec`、HTTP Runtime API（含每回合 diff）、ACP。
- **附加**：五档权限；回执；`/undo`、`/restore`；`/goal`；Fleet；PR 评审 bot；`/cost` 与未知价格；请求预览。

### 013 oh-my-pi

- **底层**：pi 分支，加 Rust 原生工具与审批；RPC、ACP、SDK。
- **附加**：结构化子 Agent 进 worktree；Agent Hub；advisor 第二模型；流式规则 TTSR；LSP、调试器；hashline 编辑；回退链；`/collab`。

### 014 Deep Agents

- **底层**：LangGraph 上的库；可插拔沙箱后端；`dcode` 终端 Agent；ACP。
- **附加**：HITL 审批；工具输出落盘；记忆、技能；Talon 常驻运行时（实验）；详尽的威胁模型。

### 015 Qwen Code

- **底层**：TypeScript；`-p`、`qwen --acp`、三语言 SDK，另有 HTTP + SSE daemon。
- **附加**：`/goal` 独立验证者；Agent Arena；动态工作流；Agent 团队；自动技能；cron；中国 IM 渠道。

### 016 Crush

- **底层**：Go；本地模式或 `crush server`；HTTP API。FSL 许可。
- **附加**：LSP；共享工作区；宿主集成端点（随下一条提示送达的备注）；MCP Channels；Bash 插件。

### 017 Kilo Code

- **底层**：OpenCode 分支 + VS Code / JetBrains，CLI 提供 `kilo acp`。
- **附加**：代码索引、记忆、云 Agent、PR 评审、模型网关。

### 018 mini-swe-agent

- **底层**：约 100 行 Agent，只用 bash，线性历史，可换执行环境。
- **附加**：几乎没有；作为评测基线与复杂度参照。

### 019 Kimi Code

- **底层**：单二进制；`-p --output-format stream-json`；ACP；本机 Web。
- **附加**：三档权限按「何时仍要问」定义；Tower 多 Agent（mission + worktree + 独立评审）；从 Claude Code、Codex 导入会话；视频输入；插件市场显示信任级别。

## 7. 独有或少见的功能

| 功能 | harness | 要点 |
|---|---|---|
| steer 跳过未开始的串行工具 | 001 OpenClaw | 跳过的调用补合成结果 |
| 运行时可换 | 001 OpenClaw | provider / model / runtime / channel 分层 |
| 改写历史分级确认 | 002 Hermes | 深度回退要显式确认 |
| 撤销后提示回到输入框 | 003 OpenCode | 提交时才真正生效，可 redo |
| 借另一 harness 只调模型 | 003 OpenCode | Claude Agent provider |
| 规则带内置测试 | 004 Codex | execpolicy 的 `match` / `not_match` |
| 两种中途消息 | 005 pi | steering 与 follow-up |
| 前后端协议即 ACP | 010 goose | 桌面 ↔ `goose serve` |
| 仓库地图 | 011 Aider | tree-sitter + 图排序 |
| 回执、请求预览 | 012 Codewhale | 回合内所有副作用可核对 |
| 流式规则 TTSR | 013 oh-my-pi | 命中正则才注入规则并重试 |
| 结构化子 Agent 结果 | 013 oh-my-pi | 按 schema 校验 |
| 详尽威胁模型 | 014 Deep Agents | 约 118 KB |
| 目标独立验证 | 015 Qwen Code | 验证者判定完成 + 预算 |
| 下一条提示附带备注 | 016 Crush | 不触发运行、不进聊天 |
| 100 行基线 | 018 mini-swe-agent | 只用 bash |
| Tower | 019 Kimi Code | mission 各自分支、独立评审、合并检查 |

## 8. 趋势

- **底座化**：pi 是 OpenClaw、oh-my-pi、OmO、ThinkRail 的底座；OpenCode 是 Kilo、OpenChamber 的底座；Qwen Code 源自 Gemini CLI。新 harness 越来越多是分支或封装，而不是从零写循环。
- **服务化**：OpenCode、Crush、Codex、Codewhale、goose、Qwen Code 都把 Agent 放进后台服务，TUI 退为客户端。这与 Loom 的 loomd 结构相同。
- **ACP 收敛**：19 个中有 11 个提供 ACP 服务端；OpenClaw、OpenHands、goose 还把 ACP 当作调用外部 harness 的方式。
- **harness 与 ADE 的边界在模糊**：OpenHands 已变成 ADE；OpenCode、Cline、goose、Qwen Code 都有桌面应用；Kimi 的 Tower、Qwen 的 Arena 把 worktree 并行做进了 harness 内部。
- **权限档位趋同**：多数在「逐项问 / 自动接受编辑 / 计划只读 / 模型审核 / 全部放行」之间取几档。

对 Loom 的取舍建议见 [Harness 调研 · 对 Loom 的启示](harness-products.md#对-loom-的启示)。
