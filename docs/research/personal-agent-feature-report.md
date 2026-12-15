# 个人 Agent 功能报告

> 2026-12-14 补查　[逐款功能、架构与资料范围](products.md) · [按主题查原文](sources.html) · [开发参考](README.md)。沿用初查的产品样本与星数，已核实的功能项按新证据更新。

2026-12-10。基于 [个人 Agent 产品调研](personal-agent-products.md) 中 22 个项目的笔记整理。笔记 001–018 按 GitHub 星数从高到低编号，019–022 是补入的四个项目，都放在 [personal-agent/](personal-agent/) 下。

阅读说明：

- 「具备」以笔记所列官方资料和实现为准。初查时多数产品只读了 README，所以表中没有列出某个产品，只表示调研中没有看到，不等于确认没有。
- 「目录」表示只在文件树中看到相关目录或文件，没有读文档；「？」表示没有核实。
- 「编码 Agent」指 Claude Code、Codex、OpenCode 等 CLI；Loom 驱动的就是它们。个人 Agent 多数自带 Agent 循环，少数把编码 Agent 当作 runtime。
- 编码体系参照 [ADE 功能报告](ade-feature-report.md)：U 为底层，B 为基础功能，A 为附加功能。两份报告的 A 编号各自独立。

## 目录

1. [功能分层与编码](#1-功能分层与编码)
2. [各产品的底层](#2-各产品的底层)
3. [共用技术](#3-共用技术)
4. [基础功能对照](#4-基础功能对照)
5. [附加功能：哪些产品具备](#5-附加功能哪些产品具备)
6. [横向对比：六种路线](#6-横向对比六种路线)
7. [纵向对比：演化脉络](#7-纵向对比演化脉络)
8. [综合调研排名](#8-综合调研排名)
9. [对 Loom 的启示](#9-对-loom-的启示)

## 1. 功能分层与编码

### 1.1 底层（U）

| 编码 | 底层 | 说明 |
|---|---|---|
| U1 | 客户端形态 | CLI / TUI、Web 控制台、Electron / Tauri 桌面、原生 App、手机、IM |
| U2 | 常驻进程 | gateway / daemon；单进程还是多服务；是否装为系统服务 |
| U3 | Agent loop 来源 | 自研循环，或复用 pi、Claude Agent SDK、Codex app-server、ACP Agent |
| U4 | 模型接入 | 多 provider、本地模型、订阅登录、路由与故障切换 |
| U5 | 渠道接入 | IM 适配器的组织方式（内置、插件、技能） |
| U6 | 控制面协议 | 客户端与 gateway 之间：WebSocket、HTTP / SSE、ACP、OpenAI 兼容 API |
| U7 | 存储与记忆底座 | Markdown 文件、SQLite + FTS、向量库、外部数据库 |
| U8 | 执行隔离 | 宿主直接执行、OS 沙箱、容器、WASM |

### 1.2 基础功能（B）

一个个人 Agent 的最低要求。22 个产品中大多数具备。

| 编码 | 基础功能 |
|---|---|
| B1 | 多模型 provider |
| B2 | IM 渠道 |
| B3 | 跨会话的持久记忆 |
| B4 | 工具：shell、文件、网页 |
| B5 | 技能（SKILL.md 等） |
| B6 | 定时任务 |
| B7 | 会话管理 |
| B8 | 审批与访问控制（命令审批、私信配对、白名单） |

### 1.3 附加功能（A）

| 分组 | 编码与功能 |
|---|---|
| 记忆与人格 | A01 人格文件 · A02 用户画像 · A03 后台记忆整理 · A04 混合检索 · A05 知识库 / Wiki / RAG · A06 事件触发的前瞻记忆 |
| 自我改进 | A07 自动沉淀与改进技能 · A08 技能 / 插件市场 · A09 从其他 Agent 迁移导入 |
| 主动性 | A10 心跳与持续运行 · A11 Webhook、邮件等事件触发 · A12 持续目标（goal 循环） |
| 回合控制 | A13 回合中 steer / 排队 · A14 检查点与回退 |
| 多 Agent | A15 子 Agent 委派 · A16 多 Agent 路由、团队 · A17 驱动外部编码 Agent |
| 执行与安全 | A18 容器 / OS 沙箱 · A19 WASM 沙箱 · A20 凭据隔离 · A21 不可信内容与注入防护 |
| 设备与多端 | A22 原生 / 桌面 App · A23 手机 App · A24 设备节点 · A25 语音 · A26 浏览器自动化 / 计算机使用 · A27 嵌入式与低资源硬件 |
| 集成 | A28 MCP · A29 插件 SDK · A30 对外接口（OpenAI 兼容、ACP 服务端、A2A）· A31 应用连接器 |
| 运维与访问 | A32 Web 控制台 · A33 用量与成本 · A34 多用户 · A35 复用订阅登录 · A36 远程访问（隧道、SSH、配对） |

## 2. 各产品的底层

| 编号 | 产品 | 客户端（U1） | 常驻进程（U2） | Agent loop（U3） | 隔离（U8） | 存储（U7） |
|---|---|---|---|---|---|---|
| 001 | [OpenClaw](personal-agent/001-openclaw.md) | macOS 菜单栏 App（Swift）、iOS / Android 节点、Control UI、CLI、TUI | Node Gateway，WS `127.0.0.1:18789` | 自带（基于 pi）；插件 harness：codex、copilot；CLI 后端：claude-cli | 可选沙箱；exec approvals | Markdown + Agent 级 SQLite |
| 002 | [Hermes Agent](personal-agent/002-hermes-agent.md) | CLI、React TUI、Electron、Web dashboard | messaging gateway | 自研 `AIAgent`；可选 Codex app-server | 多种终端后端 | SQLite + FTS5；Markdown |
| 003 | [nanobot](personal-agent/003-nanobot.md) | WebUI（四栏）、TUI | Python gateway（~149 MiB） | 自研 AgentLoop + AgentRunner | bwrap / Seatbelt 可配 | Markdown 四层 + git 记录 |
| 004 | [CowAgent](personal-agent/004-cowagent.md) | Web 控制台、桌面、手机 App | `cow` 服务 | 自研 Agent Core | ？ | 三层记忆 + 向量 |
| 005 | [AstrBot](personal-agent/005-astrbot.md) | Web ChatUI、桌面外壳 | Python 服务 | 分阶段消息处理 | Agent Sandbox | 知识库检索，画像未核 |
| 006 | [QwenPaw](personal-agent/006-qwenpaw.md) | Console、TUI、桌面 | Python 服务 / Docker | AgentScope；Codex、Qoder 插件 | 内核级 Sandbox | ReMe 三层记忆 |
| 007 | [Khoj](personal-agent/007-khoj.md) | Web、桌面、手机、Obsidian、Emacs | Python 服务 | 自研 | ？ | 文档索引 |
| 008 | [ZeroClaw](personal-agent/008-zeroclaw.md) | CLI、Web dashboard | Rust 单二进制 | 自研 | Landlock / Bubblewrap / Seatbelt / Docker | TOML 配置 + 记忆 |
| 009 | [NanoClaw](personal-agent/009-nanoclaw.md) | IM、终端 | 一个 Node 宿主进程 | **Claude Agent SDK**（默认）、Codex、Cursor、OpenCode | 每会话一个容器 | 每组 `CLAUDE.md` / `AGENTS.md` |
| 010 | [PicoClaw](personal-agent/010-picoclaw.md) | WebUI Launcher、托盘、Android | Go 单二进制 | 自研 | `.security.yml` | JSONL |
| 011 | [OpenJarvis](personal-agent/011-openjarvis.md) | CLI、浏览器 GUI、桌面 | Python + Rust 扩展 | 自研，八个内置 Agent | 能力策略，隔离待核 | 检索库与个人事实存储 |
| 012 | [Leon](personal-agent/012-leon.md) | Web App | Node 服务 | 自研持续循环 | 工具在隔离 worker | 多层记忆，按 profile 隔离 |
| 013 | [OpenHarness / ohmo](personal-agent/013-openharness.md) | React TUI、IM | ohmo gateway | 自研 harness；可启动其他 CLI | PermissionChecker | `~/.ohmo/` Markdown |
| 014 | [Octop](personal-agent/014-octop.md) | Web、桌面、CLI | 单进程 FastAPI | Octop Harness | Docker 工作区后端 | SQLite / PostgreSQL；COS / S3 |
| 015 | [IronClaw](personal-agent/015-ironclaw.md) | REPL、Web gateway | Rust 后台服务 | 自研 | WASM + Docker | 本地加密；全文 + 向量 |
| 016 | [Brigade](personal-agent/016-brigade.md) | TUI、IM、可穿戴 | Node gateway | 自研 | 审批 | 文件或自托管 Convex |
| 017 | [NullClaw](personal-agent/017-nullclaw.md) | CLI；nullhub | Zig 单二进制 | 自研 | landlock / firejail / bubblewrap / docker | 10 种记忆引擎 |
| 018 | [Nod](personal-agent/018-nod.md) | Electron、IM | Fastify + PostgreSQL / pg-boss | **pi** | 工作区沙箱；密钥不入沙箱 | PostgreSQL |
| 019 | [LobsterAI](personal-agent/019-lobsterai.md) | Electron 桌面、悬浮球 | App 自身 | DeepSeek Harness | 权限预设 | Markdown + SQLite 调度 |
| 020 | [Moltis](personal-agent/020-moltis.md) | Web UI、**原生桌面（gpui）经本机 / HTTPS / SSH 连接** | Rust 单二进制 daemon | 自研；ACP 驱动 codex-acp、claude-agent-acp | Docker / Podman / Apple Container + WASM | SQLite + 全文 + 向量 |
| 021 | [Boop](personal-agent/021-boop.md) | iMessage、调试面板 | Node 服务 + ngrok | **Claude Agent SDK 或 Codex app-server** | 调度者最小权限 | Convex |
| 022 | [PhoneClaw](personal-agent/022-phoneclaw.md) | SwiftUI iOS、灵动岛、小组件；Mac Gateway | iPhone App；Mac 端常驻 Gateway | 自研 | 确认危险操作 | 端侧 |
| — | **Loom** | SwiftUI | loomd daemon | **Codex app-server、Claude stream-json、ACP** | 三档权限 + 审批卡片 | SQLite |

## 3. 共用技术

### 3.1 Agent loop 从哪里来（U3）

| 路线 | 产品 | 说明 |
|---|---|---|
| 自研循环 | 002、003、004、008、010、011、012、013、015、016、017、020、022 | 多数产品的核心竞争力就在循环本身（Leon 作者专门强调「不套别人的 loop」） |
| 复用 pi | 001（内置 runtime 基于 pi）、018 | pi 正在成为「可嵌入的 Agent 循环」 |
| 复用编码 Agent（Claude Agent SDK、Codex app-server、ACP） | 009、021；可选：001、002、006、013、014、020 | 直接用用户的 Claude Code / Codex 订阅，省去 API key |
| 自有 harness 产品 | 006（AgentScope）、014（Octop Harness）、019（DeepSeek Harness） | 大厂把 harness 做成独立产品，个人 Agent 是它的应用层 |

结论：**「把 Claude Code / Codex 当作 runtime」正在从边缘做法变成主流选项**。OpenClaw、Hermes 都加了 Codex 运行时，NanoClaw 默认就是 Claude Agent SDK，ohmo 和 Boop 也主打「用你的订阅」。这正是 Loom 的路线：Loom 不自研循环，而是驱动用户已登录的 CLI。

### 3.2 记忆文件约定

工作区 Markdown 已形成事实标准：

| 文件 | 作用 | 产品 |
|---|---|---|
| `SOUL.md` | 人格、语气 | 001、002、003、013（`soul.md`）、019 |
| `USER.md` | 用户画像、偏好 | 001、002、003、013、019 |
| `MEMORY.md` | Agent 自己的长期笔记 | 001、002、003、004、019 |
| `AGENTS.md` / `CLAUDE.md` | 工作区说明 | 009、019；002 读取 `AGENTS.md`、`CLAUDE.md`、`.cursorrules` |

在此之上的共同模式是「**短期 → 摘要 → 长期**」三层，再加一个**后台整理**任务：OpenClaw 的 Dreaming、nanobot 的 Dream（git 记录）、CowAgent 的 Deep Dream、Brigade 的夜间反思、Boop 的对抗式整合。

### 3.3 安全模型

| 做法 | 产品 |
|---|---|
| 私信配对、白名单 | 001、002、017 |
| 风险分级的默认自治档 | 008（supervised）、019（read-only / workspace-write / full） |
| 审批只能收紧配置 | 001 |
| 容器 / OS 沙箱 | 005、006、008、009、015、017、020 |
| WASM 能力授权 | 015、020 |
| 密钥在宿主边界注入、不进入沙箱或模型 | 009（凭据网关）、015、018（Vault）、020 |
| 外部内容标记为数据 | 015、018；001 把入站消息视为不可信 |
| 记忆按来源隔离、来源可追溯 | 001（provenance）、016（origin + 写入门） |
| 服务端策略而非提示约束 | 018 |

### 3.4 渠道与多端

几乎所有产品都把 IM 当作主要「客户端」：在手机上用 Telegram、微信、飞书发消息，比做一个 App 更省事。原生 App 只有 OpenClaw（macOS、iOS、Android）、Moltis（gpui 桌面）、PhoneClaw（iOS）自己做；Hermes 的 Mac 和 iOS 客户端由社区补位（见产品页「周边生态」）。

## 4. 基础功能对照

✓ 具备 · 部分 · 目录（仅文件树可见）· ？ 未核实 · ✗ 不具备。

| 编号 | 产品 | B1 多模型 | B2 IM 渠道 | B3 持久记忆 | B4 工具 | B5 技能 | B6 定时任务 | B7 会话 | B8 审批与访问控制 |
|---|---|---|---|---|---|---|---|---|---|
| 001 | [OpenClaw](personal-agent/001-openclaw.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 002 | [Hermes Agent](personal-agent/002-hermes-agent.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 003 | [nanobot](personal-agent/003-nanobot.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 004 | [CowAgent](personal-agent/004-cowagent.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 005 | [AstrBot](personal-agent/005-astrbot.md) | ✓ | ✓ | 部分 | ✓ | ✓ | ✓ | ✓ | ✓ |
| 006 | [QwenPaw](personal-agent/006-qwenpaw.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 007 | [Khoj](personal-agent/007-khoj.md) | ✓ | 部分 | ✓ | 部分 | ？ | ✓ | ✓ | ？ |
| 008 | [ZeroClaw](personal-agent/008-zeroclaw.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 009 | [NanoClaw](personal-agent/009-nanoclaw.md) | 部分 | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 010 | [PicoClaw](personal-agent/010-picoclaw.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 011 | [OpenJarvis](personal-agent/011-openjarvis.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 部分 |
| 012 | [Leon](personal-agent/012-leon.md) | ✓ | ？ | ✓ | ✓ | ✓ | 目录 | ✓ | 目录 |
| 013 | [OpenHarness / ohmo](personal-agent/013-openharness.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 014 | [Octop](personal-agent/014-octop.md) | ✓ | ✓ | ✓ | ✓ | 部分 | ✓ | ✓ | ✓ |
| 015 | [IronClaw](personal-agent/015-ironclaw.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 016 | [Brigade](personal-agent/016-brigade.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 017 | [NullClaw](personal-agent/017-nullclaw.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 018 | [Nod](personal-agent/018-nod.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 019 | [LobsterAI](personal-agent/019-lobsterai.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 020 | [Moltis](personal-agent/020-moltis.md) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 021 | [Boop](personal-agent/021-boop.md) | 部分 | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| 022 | [PhoneClaw](personal-agent/022-phoneclaw.md) | 部分 | ✗ | ？ | ✓ | ✓ | ✗ | ✓ | ✓ |

按本表的 ✓ 统计，14 个产品八项均有依据，19 个至少确认具备七项；差异主要在技能（B5）和审批（B8）的成熟度。

## 5. 附加功能：哪些产品具备

数量列为「具备数 + 部分 / 目录数」，共 22 个产品。

| 编码 | 附加功能 | 具备的产品 | 数量 |
|---|---|---|---:|
| A01 | 人格文件（SOUL.md 等） | 001、002、003、013、019；部分：014、015 | 5+2 |
| A02 | 用户画像（USER.md 等） | 001、002、003、013、019 | 5 |
| A03 | 后台记忆整理（Dream / 反思） | 001、003、004、016、021；部分：002、006、019 | 5+3 |
| A04 | 混合检索（全文 + 向量） | 001、002、004、007、015、016、020、021；部分：012 | 8+1 |
| A05 | 知识库 / Wiki / RAG | 001、003、004、006、007、014；部分：002、005 | 6+2 |
| A06 | 事件触发的前瞻记忆 | 001 | 1 |
| A07 | 自动沉淀与改进技能 | 001、002、004、020；部分：015 | 4+1 |
| A08 | 技能 / 插件市场 | 001、002、004、005、006、011；部分：019 | 6+1 |
| A09 | 从其他 Agent 迁移导入 | 001、002、006、020；部分：011 | 4+1 |
| A10 | 心跳与持续运行 | 001、002、011、015；部分：003 | 4+1 |
| A11 | Webhook、邮件等事件触发 | 001、003、008、015、020；部分：002、010 | 5+2 |
| A12 | 持续目标（goal 循环） | 001、002 | 2 |
| A13 | 回合中 steer / 排队 | 001、003、010；部分：002 | 3+1 |
| A14 | 检查点与回退 | 002、006、020；部分：019 | 3+1 |
| A15 | 子 Agent 委派 | 001、002、004、006、010、013、016、017、019、020、021；部分：003、005 | 11+2 |
| A16 | 多 Agent 路由、团队 | 001、004、006、009、013、014、016、019；部分：002、007 | 8+2 |
| A17 | 驱动外部编码 Agent（Claude Code、Codex、ACP） | 001、002、006、009、014、020、021；部分：013、022 | 7+2 |
| A18 | 容器 / OS 沙箱 | 001、002、005、006、008、009、014、015、017、020；部分：003、012 | 10+2 |
| A19 | WASM 沙箱 | 015、020 | 2 |
| A20 | 凭据隔离（Vault、凭据网关） | 001、002、009、015、018、020 | 6 |
| A21 | 不可信内容与注入防护 | 015、018；部分：001、006、008、014、016 | 2+5 |
| A22 | 原生 / 桌面 App | 001、002、004、005、006、007、011、014、018、019、020；部分：010、012 | 11+2 |
| A23 | 手机 App | 001、004、007、010、022；部分：002、016 | 5+2 |
| A24 | 设备节点（相机、位置、健康） | 001、022 | 2 |
| A25 | 语音（STT、TTS、唤醒词） | 001、002、007、011、017、020、022；部分：004、005、012、019 | 7+4 |
| A26 | 浏览器自动化 / 计算机使用 | 001、002、004、006、014、018、019、020；部分：003、005、012、021 | 8+4 |
| A27 | 嵌入式与低资源硬件 | 008、010、017；部分：022 | 3+1 |
| A28 | MCP | 001、002、003、004、006、010、013、014、015、016、017、018、019、020；部分：005、011 | 14+2 |
| A29 | 插件 SDK | 001、002、005、006、014、015、019；部分：009 | 7+1 |
| A30 | 对外接口（OpenAI 兼容、ACP 服务端、A2A） | 001、002、003、004、008、014、020；部分：006 | 7+1 |
| A31 | 应用连接器（Composio、OAuth 套件） | 011、014、016、018、021；部分：002、019 | 5+2 |
| A32 | Web 控制台 | 001、002、003、004、005、006、007、008、010、012、014、015、020、021；部分：017 | 14+1 |
| A33 | 用量与成本 | 001、002、011、018、021 | 5 |
| A34 | 多用户 / 多租户 | 001、006、014 | 3 |
| A35 | 复用订阅登录（Claude Code、Codex、ChatGPT） | 001、002、003、004、008、009、013、016、018、021；部分：020 | 10+1 |
| A36 | 远程访问（隧道、SSH、配对） | 001、003、016、017、020、022；部分：002、014 | 6+2 |

最普遍的附加功能：MCP、Web 控制台（各 14 个）；子 Agent、桌面 App（各 11 个）；沙箱、复用订阅登录（各 10 个）。最少见、也最有特色的：事件触发的前瞻记忆（A06，仅 001）、持续目标（A12，001、002）、WASM 沙箱（A19，015、020）、设备节点（A24，001、022）。

## 6. 横向对比：六种路线

| 路线 | 产品 | 共同点 | 代表做法 |
|---|---|---|---|
| **全能平台** | 001 OpenClaw、002 Hermes | 渠道、记忆、技能、自学习、多端全覆盖，生态最大 | OpenClaw 重「多端与设备」，Hermes 重「学习循环」 |
| **轻量重写** | 003 nanobot、009 NanoClaw、010 PicoClaw、008 ZeroClaw、017 NullClaw | 以「比 OpenClaw 小」为卖点：可读性（NanoClaw）、内存（PicoClaw、NullClaw）、单二进制（ZeroClaw） | NanoClaw 不做配置项，「定制 = 让编码 Agent 改代码」 |
| **安全优先** | 015 IronClaw、018 Nod、020 Moltis | 密钥不进模型、策略在服务端、可审计 | Nod 按「本次请求」审核每个动作 |
| **国内 IM 与大厂 harness** | 004 CowAgent、005 AstrBot、006 QwenPaw、014 Octop、019 LobsterAI | 微信、飞书、钉钉、QQ；大厂把自家 harness 包成个人 Agent | QwenPaw 带端侧模型；Octop 面向家庭多用户 |
| **订阅复用** | 009 NanoClaw、013 ohmo、016 Brigade、021 Boop | 直接用 Claude Code / Codex 登录，不需要 API key | Boop 同时支持 Claude Agent SDK 与 Codex app-server |
| **本地 / 端侧** | 011 OpenJarvis、012 Leon、022 PhoneClaw、007 Khoj | 本地模型、个人数据、隐私 | PhoneClaw 在 iPhone 上跑模型，必要时借 Mac |

各路线的相同点：都以「常驻 + 记忆 + 技能 + 定时」为骨架；都用 Markdown 存人格和记忆；都在 2026 年把 MCP、子 Agent、沙箱补成标配。

不同点主要在三个取舍：

1. **循环自研还是复用**：自研的产品在记忆和学习上做得深（Hermes、Leon）；复用编码 Agent 的产品功能面窄，但模型能力最强、维护成本最低（NanoClaw、Boop）。
2. **大而全还是小而可审计**：OpenClaw 约 110 万行（Moltis README 统计）；NanoClaw、Moltis 公开宣称可读、可审计。
3. **安全默认值**：OpenClaw 主会话默认在宿主执行；NanoClaw、Moltis 默认在容器执行；Nod 默认每个超出请求的动作都要确认。

## 7. 纵向对比：演化脉络

以下关系均来自各项目 README 的自述或仓库描述：

| 关系 | 出处 |
|---|---|
| OpenClaw 前身为 Clawdbot、Moltbot | [cloudflare/moltworker](https://github.com/cloudflare/moltworker) 仓库描述 |
| OpenClaw 的内置 runtime 基于 pi；README 致谢 pi 作者 | 001 |
| NanoClaw 因 OpenClaw 体量太大、看不懂而重写 | 009 |
| PicoClaw 受 nanobot 启发，用 Go 重写 | 010 |
| ZeroClaw 官网提供与 Hermes、OpenClaw 的对比页 | 008 |
| Moltis 在 README 中与 OpenClaw、Hermes 逐项对比 | 020 |
| Hermes 可导入 OpenClaw、Claude Code、Codex、Cursor；OpenClaw 有 `migrate-hermes`；Moltis 有 OpenClaw 导入；QwenPaw 的 PawPort 导入 Codex、Qoder | 002、001、020、006 |
| Hermes 的 `/goal` 注明灵感来自 Codex CLI 的 `/goal` | 002 |
| OpenJarvis 可安装 Hermes、OpenClaw 的技能 | 011 |
| Khoj 团队转向新项目 Pipali | 007 |

三条主线：

1. **OpenClaw 开创品类 → 一批「更小」的重写**：nanobot（Python）→ PicoClaw（Go）→ ZeroClaw（Rust）→ NullClaw（Zig）→ MimiClaw、zclaw（单片机），每一代都以资源占用为卖点。
2. **Hermes 把「学习」做成卖点 → 自我进化成为标配**：技能自沉淀（OpenClaw self-learning、CowAgent Self-Evolution、Moltis 自动改进）、后台记忆整理在 2026 年普及。
3. **订阅复用**：从 Hermes 可选的 Codex app-server runtime，到 NanoClaw 默认 Claude Agent SDK、ohmo / Boop / Brigade 主打「用你的订阅」，**个人 Agent 与编码 Agent 正在合流**：编码 Agent 成为个人 Agent 的大脑，个人 Agent 提供常驻、渠道和记忆。

迁移工具的普及（Hermes ↔ OpenClaw、Moltis ← OpenClaw）说明 `SOUL.md`、`USER.md`、`MEMORY.md` 和技能目录已成为可迁移的事实标准。

## 8. 综合调研排名

方法：

- **热度**：星数取对数后在 22 个产品间归一化到 0–100。
- **基础 / 附加**：按第 4、5 节的表计分，✓ 记 1，部分 / 目录记 0.5，再除以项数（8、36）。功能覆盖 = 基础 × 0.4 + 附加 × 0.6。
- **工程与安全**（1–5）、**Loom 参考**（1–5）：调研者根据笔记的主观评分。前者看架构清晰度、默认安全性和可审计性；后者看与 Loom（macOS 原生、loomd、驱动编码 CLI）的相关度。
- **综合** = 热度 × 20% + 功能覆盖 × 40% + 工程与安全 × 20% + Loom 参考 × 20%。

以下为初查评分，补查不重算排名。初查只读 README 的产品功能可能被低估（「目录」和「？」不计满分），排名仅供排期参考。

| 名次 | 产品 | ★ | 热度 | 基础 | 附加 | 工程与安全 | Loom 参考 | 综合 |
|---:|---|---:|---:|---:|---:|---:|---:|---:|
| 1 | [001 OpenClaw](personal-agent/001-openclaw.md) | 395,963 | 100 | 100 | 88 | 5 | 5 | **97.0** |
| 2 | [002 Hermes Agent](personal-agent/002-hermes-agent.md) | 270,061 | 93 | 100 | 72 | 4 | 5 | **88.0** |
| 3 | [020 Moltis](personal-agent/020-moltis.md) | 3,000 | 15 | 100 | 49 | 5 | 5 | **70.6** |
| 4 | [006 QwenPaw](personal-agent/006-qwenpaw.md) | 38,677 | 59 | 100 | 43 | 4 | 3 | **66.2** |
| 5 | [009 NanoClaw](personal-agent/009-nanoclaw.md) | 31,253 | 56 | 94 | 15 | 4 | 4 | **61.8** |
| 6 | [018 Nod](personal-agent/018-nod.md) | 7,336 | 30 | 88 | 22 | 5 | 4 | **61.4** |
| 7 | [015 IronClaw](personal-agent/015-ironclaw.md) | 12,724 | 40 | 88 | 31 | 5 | 3 | **61.3** |
| 8 | [003 nanobot](personal-agent/003-nanobot.md) | 50,677 | 64 | 81 | 36 | 3 | 3 | **58.5** |
| 9 | [004 CowAgent](personal-agent/004-cowagent.md) | 48,299 | 63 | 100 | 40 | 3 | 2 | **58.3** |
| 10 | [008 ZeroClaw](personal-agent/008-zeroclaw.md) | 33,731 | 57 | 88 | 18 | 4 | 3 | **57.7** |
| 11 | [014 Octop](personal-agent/014-octop.md) | 13,244 | 41 | 94 | 38 | 3 | 3 | **56.1** |
| 12 | [016 Brigade](personal-agent/016-brigade.md) | 11,389 | 38 | 100 | 25 | 3 | 3 | **53.6** |
| 13 | [019 LobsterAI](personal-agent/019-lobsterai.md) | 6,451 | 28 | 100 | 29 | 3 | 3 | **52.6** |
| 14 | [013 OpenHarness / ohmo](personal-agent/013-openharness.md) | 16,306 | 44 | 88 | 18 | 3 | 3 | **51.2** |
| 15 | [010 PicoClaw](personal-agent/010-picoclaw.md) | 30,210 | 55 | 94 | 19 | 3 | 2 | **50.7** |
| 16 | [011 OpenJarvis](personal-agent/011-openjarvis.md) | 21,177 | 49 | 88 | 19 | 3 | 2 | **48.4** |
| 17 | [005 AstrBot](personal-agent/005-astrbot.md) | 48,244 | 63 | 81 | 21 | 3 | 1 | **46.6** |
| 18 | [012 Leon](personal-agent/012-leon.md) | 17,773 | 46 | 75 | 10 | 3 | 2 | **43.5** |
| 19 | [021 Boop](personal-agent/021-boop.md) | 1,397 | 1 | 81 | 24 | 2 | 4 | **42.9** |
| 20 | [007 Khoj](personal-agent/007-khoj.md) | 38,411 | 59 | 56 | 18 | 3 | 1 | **41.2** |
| 21 | [017 NullClaw](personal-agent/017-nullclaw.md) | 8,254 | 32 | 62 | 18 | 4 | 1 | **40.8** |
| 22 | [022 PhoneClaw](personal-agent/022-phoneclaw.md) | 1,304 | 0 | 56 | 14 | 3 | 4 | **40.3** |

按「对 Loom 的参考价值」单独排序（同分按综合分）：

| 档次 | 产品 | 主要参考点 |
|---|---|---|
| 5 | 001 OpenClaw、002 Hermes、020 Moltis | Gateway 协议与节点、steering 规则、审批收紧；`/goal`、检查点、导入；daemon + 原生客户端 + 系统通知审批 |
| 4 | 009 NanoClaw、018 Nod、021 Boop、022 PhoneClaw | 定时任务脚本门、诊断交给 Agent；服务端信任检查、花费上限；双 runtime、先草稿后发送；Bonjour 配对 |
| 3 | 003、006、008、013、014、015、016、019 | Dream 用 git 记录；检查点与文件 diff；dry-run 就绪检查；单进程可重建；密钥隐藏输入；记忆按来源隔离；产物侧栏 |
| 1–2 | 004、005、007、010、011、012、017 | 多为 IM、硬件或个人知识方向，与 Loom 交集小 |

## 9. 对 Loom 的启示

Loom 的定位是 macOS 原生的编码 Agent 工作台，不打算成为个人 Agent。但这一类产品在「常驻、主动、跨设备、安全」上走得比 ADE 更远，下面按与 Loom 现有架构（loomd + Unix socket + SQLite，Codex app-server / Claude stream-json / ACP）的契合度和用户价值排序。与 [ADE 调研的启示](ade-products.md#对-loom-的启示) 重合的项会注明。

1. **loomd 定时任务**（22 个中 18 个确认具备 B6）：按项目绑定工作目录，结果投递到系统通知或会话；支持「脚本门」，先跑廉价脚本判断有没有活再唤醒 Agent（NanoClaw）；任务有运行日志（LobsterAI）。对应 ADE A24。
2. **持续目标**：会话设目标后，由便宜的 judge 模型判断是否达成，未达成自动续写，设次数和花费上限（Hermes `/goal`）。对应 ADE A23。
3. **回合中 steer 的精确规则**：未开始的顺序工具调用跳过并补合成结果，已在运行的不打断，并行批次不设检查点（OpenClaw）。对应 ADE A06，可直接作为 Loom 实现规格。
4. **审批强化**：
   - 有效策略取更严格的一方，审批只能收紧（OpenClaw）；
   - 审批在 loomd 判定和记录，不依赖 CLI 自律；自动审核时带上「本次用户请求」作为上下文（Nod）；
   - 对外动作（push、开 PR、发消息）统一「草稿 → 确认」（Boop）；
   - 多个审批串行显示，避免吞输入（OpenHarness）。
5. **通知与 Quick Chat**：审批和完成事件以系统通知送达（Moltis）；菜单栏 ⌥Space 快速发问（OpenClaw）。对应 ADE 启示第 5 条。
6. **检查点**：每回合修改前快照，可 `/rollback`（Hermes、Moltis、QwenPaw）。对应 ADE A08，与 morph-code 的独立对象库方案一致。
7. **iOS 端连接 loomd**：Bonjour 发现 + Mac 端批准配对（PhoneClaw）；本机 / HTTPS / SSH 三种连接，钥匙串存作用域凭据、证书锁定（Moltis）；只走 SSH 不开端口（社区 Hermes Mac 客户端）。供 [iOS 端](../architecture/ios.md) 设计对照。
8. **导入原生 Agent 资料**：检测 `~/.claude`、`~/.codex`，先预览再导入，密钥需显式开关（Hermes）。对应 ADE A17。
9. **用量与上限**：每回合 token、花费，按月上限（Nod）；`/usage`、`/insights`（Hermes）。对应 ADE A14。
10. **doctor 增强**：给出 ready / warning / blocked 统一结论和下一步（OpenHarness `--dry-run`）；失败时可「让 Claude Code 只读诊断」（NanoClaw）。

暂不采用：IM 渠道、多用户、设备节点、硬件、自研记忆与技能沉淀。Loom 驱动的 CLI 已有各自的 `CLAUDE.md` / `AGENTS.md` 和技能体系，Loom 应提供查看和编辑入口，而不是另建一套。

不宜照搬：

- 主会话默认在宿主执行工具、默认开启遥测或更新上报（OpenClaw）。
- 引导注册账号、推荐自家模型或计费网关（NanoClaw 门户、CowAgent、Hermes Nous Portal、LobsterAI 内置模型）。
- 用模型判断代替确定性策略却不留记录（Nod 自己也承认会出错）。
- 把 API key 放在命令行参数里（NullClaw 的提醒）。
