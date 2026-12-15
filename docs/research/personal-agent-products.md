# 个人 Agent 产品调研：GitHub 星数排名

> 2026-12-14 补查　[逐款功能、架构与资料范围](products.md) · [按主题查原文](sources.html) · [开发参考](README.md)。沿用初查的产品样本与星数，已核实的功能项按新证据更新。

2026-12-10。状态：**排名与 22 个项目的详细调研已完成**。每个项目一篇笔记，放在 [personal-agent/](personal-agent/) 下；功能分层、横向与纵向对比、综合排名和对 Loom 的启示见 [个人 Agent 功能报告](personal-agent-feature-report.md)。

## 为什么叫「个人 Agent」

这一类以 OpenClaw、Hermes Agent 为代表。它们多自称 personal AI assistant 或 personal agent，社区也按 OpenClaw 的吉祥物称作「claw / 龙虾」类。目录没有直接叫 `agent/`：在 Loom 和 [ADE 调研](ade-products.md) 中，「Agent」已专指 Claude Code、Codex 等编码 Agent CLI，再用会混淆。

## 范围与方法

个人 Agent 在此指：**常驻运行、为一个人（或一个家庭、小团队）长期服务的通用 Agent**。一般具备：

- 一个常驻进程（gateway / daemon），用户不在电脑前时也能继续工作；
- 从聊天软件（Telegram、WhatsApp、微信、飞书等）或自己的 App 访问；
- 跨会话的持久记忆与用户画像；
- 技能、工具和定时任务，可以主动执行。

以下不计入：编码 Agent 本身（Claude Code、Codex、OpenCode、claw-code 等）、ADE、Agent 框架与 SDK（LangChain、CrewAI、Letta）、通用聊天客户端、记忆层、技能合集、单一用途 Agent（交易、科研、求职），以及依附于某个 Agent 的面板和客户端（单列在「周边生态」）。

检索过程：

1. GitHub 话题检索 15 个：`openclaw`、`clawdbot`、`moltbot`、`hermes-agent`、`personal-assistant`、`personal-ai`、`personal-agent`、`ai-personal-assistant`、`ai-assistant`、`ai-agent`、`autonomous-agent`、`self-hosted-ai`、`claw`、`nanobot`、`openclaw-alternative` 等。
2. 关键词检索 20 余组：`personal AI assistant`、`openclaw alternative`、`lightweight openclaw`、`self-improving agent`、`always-on agent`、`agent that grows with you`、`AI assistant telegram whatsapp`、`personal agent runtime`、`24/7 agent`、`lobster`，以及名称中含 `claw`、`hermes` 的仓库。
3. 每次按星数取前 60 条，去重后约 1080 个仓库；逐条按上面的定义筛选。
4. 星数、语言、最近推送、许可证用 GitHub GraphQL API 在同一天统一取值。星数只反映热度，不代表与 Loom 的相关度。

「形态」按仓库描述和 README 初判；详细调研的 22 个以笔记为准。

## 排名（1000 星以上，共 47 个）

| # | 项目 | ★ | 语言 | 最近推送 | 形态 | 简介 | 笔记 |
|---|---|---:|---|---|---|---|---|
| 1 | [openclaw/openclaw](https://github.com/openclaw/openclaw) | 395,963 | TypeScript | 12-10 | Gateway + 全平台 App | 本机 Gateway，20+ IM 渠道，macOS / iOS / Android 节点 | [001](personal-agent/001-openclaw.md) |
| 2 | [NousResearch/hermes-agent](https://github.com/NousResearch/hermes-agent) | 270,061 | Python | 12-10 | CLI / TUI + Gateway | 内置学习循环：自建技能、用户画像、会话搜索 | [002](personal-agent/002-hermes-agent.md) |
| 3 | [HKUDS/nanobot](https://github.com/HKUDS/nanobot) | 50,677 | Python | 12-10 | WebUI + Gateway | 轻量个人 Agent，多栏 WebUI | [003](personal-agent/003-nanobot.md) |
| 4 | [zhayujie/CowAgent](https://github.com/zhayujie/CowAgent) | 48,299 | Python | 12-10 | Web + 桌面 + 手机 | 国内 IM 覆盖最全；三层记忆、知识库、自我进化 | [004](personal-agent/004-cowagent.md) |
| 5 | [AstrBotDevs/AstrBot](https://github.com/AstrBotDevs/AstrBot) | 48,244 | Python | 12-10 | IM 机器人平台 | 3000+ 插件，QQ / 微信 / 飞书 / 钉钉 | [005](personal-agent/005-astrbot.md) |
| 6 | [agentscope-ai/QwenPaw](https://github.com/agentscope-ai/QwenPaw) | 38,677 | Python | 12-10 | Console + 桌面 | 阿里 AgentScope；端侧模型；安全功能最全 | [006](personal-agent/006-qwenpaw.md) |
| 7 | [khoj-ai/khoj](https://github.com/khoj-ai/khoj) | 38,411 | Python | 08-02 | Web + 多端 | AI 第二大脑，个人文档检索 | [007](personal-agent/007-khoj.md) |
| 8 | [zeroclaw-labs/zeroclaw](https://github.com/zeroclaw-labs/zeroclaw) | 33,731 | Rust | 12-10 | 单二进制 | 30+ 渠道、OS 沙箱、硬件外设、SOP 引擎 | [008](personal-agent/008-zeroclaw.md) |
| 9 | [nanocoai/nanoclaw](https://github.com/nanocoai/nanoclaw) | 31,253 | TypeScript | 12-10 | 宿主进程 + 容器 | 小到能看懂；默认 Claude Agent SDK，每个 Agent 一个容器 | [009](personal-agent/009-nanoclaw.md) |
| 10 | [sipeed/picoclaw](https://github.com/sipeed/picoclaw) | 30,210 | Go | 11-26 | 单二进制 | 10 美元硬件、<10 MB 内存 | [010](personal-agent/010-picoclaw.md) |
| 11 | [open-jarvis/OpenJarvis](https://github.com/open-jarvis/OpenJarvis) | 21,177 | Python | 12-10 | CLI + 桌面 | 斯坦福，本地优先，能耗为一等指标 | [011](personal-agent/011-openjarvis.md) |
| 12 | [leon-ai/leon](https://github.com/leon-ai/leon) | 17,773 | TypeScript | 12-10 | Web（2.0 预览） | 2017 年起的个人助手，自研 Agent 循环 | [012](personal-agent/012-leon.md) |
| 13 | [HKUDS/OpenHarness](https://github.com/HKUDS/OpenHarness) | 16,306 | Python | 11-23 | harness + IM | `oh` harness 与个人 Agent `ohmo` | [013](personal-agent/013-openharness.md) |
| 14 | [TencentCloud/Octop](https://github.com/TencentCloud/Octop) | 13,244 | Python | 12-10 | Web + 桌面 | 腾讯云；多用户、专家团队、ACP 双向 | [014](personal-agent/014-octop.md) |
| 15 | [nearai/ironclaw](https://github.com/nearai/ironclaw) | 12,724 | Rust | 11-09 | 后台服务 + Web | 安全优先：WASM 沙箱、凭据注入、注入防护 | [015](personal-agent/015-ironclaw.md) |
| 16 | [wangrongding/wechat-bot](https://github.com/wangrongding/wechat-bot) | 11,592 | JavaScript | 12-05 | IM 桥接 | 把微信 / 飞书 / Telegram / WhatsApp 消息转给模型或 Pi | 未详细调研：以 IM 桥接为主，Agent 能力来自外部 |
| 17 | [spinabot/brigade](https://github.com/spinabot/brigade) | 11,389 | TypeScript | 12-01 | TUI + IM | 组织架构式 Agent 团队，共享记忆 Tideline | [016](personal-agent/016-brigade.md) |
| 18 | [nullclaw/nullclaw](https://github.com/nullclaw/nullclaw) | 8,254 | Zig | 10-08 | 单二进制 | 678 KB、~1 MB 内存 | [017](personal-agent/017-nullclaw.md) |
| 19 | [n8n-io/nod](https://github.com/n8n-io/nod) | 7,336 | TypeScript | 12-10 | 服务 + Electron | n8n 出品；服务端信任检查、Vault、花费上限 | [018](personal-agent/018-nod.md) |
| 20 | [liliMozi/openhanako](https://github.com/liliMozi/openhanako) | 6,913 | TypeScript | 12-08 | — | 有记忆、个性和自主性的个人 Agent | |
| 21 | [CopilotKit/openfuse](https://github.com/CopilotKit/openfuse) | 6,680 | TypeScript | 12-10 | Web | 带浏览器、终端、文件的个人 Agent（AG-UI） | |
| 22 | [simplexai-labs/linger](https://github.com/simplexai-labs/linger) | 6,506 | TypeScript | 12-10 | 桌面 | 完全在 PC 上运行的个人 Agent | |
| 23 | [netease-youdao/LobsterAI](https://github.com/netease-youdao/LobsterAI) | 6,451 | TypeScript | 12-10 | 桌面（Electron） | 网易有道；桌面 Cowork + IM + 定时任务 | [019](personal-agent/019-lobsterai.md) |
| 24 | [memovai/mimiclaw](https://github.com/memovai/mimiclaw) | 5,849 | C | 12-04 | 单片机 | 5 美元芯片上的个人 Agent，无操作系统 | |
| 25 | [the-open-agent/openagent](https://github.com/the-open-agent/openagent) | 5,785 | Go | 12-09 | — | 个人助手：RAG、computer-use、浏览器 | |
| 26 | [nano-muse/nanoMuse](https://github.com/nano-muse/nanoMuse) | 4,378 | Kotlin | 12-10 | 多设备 App | 一个有名字和形象、跨设备的个人 Agent | |
| 27 | [cosmicstack-labs/mercury-agent](https://github.com/cosmicstack-labs/mercury-agent) | 4,114 | TypeScript | 12-10 | 多渠道 | 「灵魂驱动」，权限加固的工具与 token 预算 | |
| 28 | [nextlevelbuilder/goclaw](https://github.com/nextlevelbuilder/goclaw) | 3,730 | Go | 12-10 | 服务 | 用 Go 重写的 OpenClaw，多租户隔离 | |
| 29 | [TinyAGI/tinyagi](https://github.com/TinyAGI/tinyagi) | 3,636 | TypeScript | 03-30 | 编排 | 一人公司的 Agent 团队编排（原 TinyClaw） | 3 月后无推送 |
| 30 | [Mirix-AI/MIRIX](https://github.com/Mirix-AI/MIRIX) | 3,528 | Python | 12-07 | 桌面 | 多 Agent 个人助手，记录屏幕活动用于记忆 | |
| 31 | [moltis-org/moltis](https://github.com/moltis-org/moltis) | 3,000 | Rust | 12-10 | daemon + 原生桌面 | 单二进制 Agent 服务器，沙箱、Vault、ACP 双向 | [020](personal-agent/020-moltis.md) |
| 32 | [kevinluosl/deepbot](https://github.com/kevinluosl/deepbot) | 2,682 | TypeScript | 05-23 | 系统级 | 个人与企业的系统级 AI 助手 | |
| 33 | [espressif/esp-claw](https://github.com/espressif/esp-claw) | 2,450 | C | 11-12 | IoT | 乐鑫：IoT 设备上的 Agent 框架 | |
| 34 | [ShenSeanChen/waku-agent](https://github.com/ShenSeanChen/waku-agent) | 2,430 | Python | 12-09 | harness | 自有的 Agent harness：循环、记忆、评测、常驻层 | |
| 35 | [Open-Curiosity/gini-agent](https://github.com/Open-Curiosity/gini-agent) | 2,420 | TypeScript | 07-18 | — | 会记忆和学习的 Agent | |
| 36 | [MemTensor/memmy-agent](https://github.com/MemTensor/memmy-agent) | 2,386 | TypeScript | 12-10 | — | 个人 Agent + 供所有 Agent 共用的本地记忆中心 | |
| 37 | [skalesapp/skales](https://github.com/skalesapp/skales) | 2,246 | — | 11-24 | 全平台 App | 个人 Agent harness，覆盖 macOS / Windows / Linux / 手机 | |
| 38 | [tnm/zclaw](https://github.com/tnm/zclaw) | 2,246 | C | 05-17 | ESP32 | 888 KiB 的个人助手 | |
| 39 | [RedPlanetHQ/core](https://github.com/RedPlanetHQ/core) | 2,038 | TypeScript | 12-06 | — | 个人 AI OS | |
| 40 | [openakita/openakita](https://github.com/openakita/openakita) | 2,034 | Python | 09-24 | 框架 | 带技能与 Agent 架构的 AI 助手框架 | |
| 41 | [siddsachar/row-bot](https://github.com/siddsachar/row-bot) | 1,703 | Python | 12-10 | 本地 | 本地优先，记住重点、在文件中工作 | |
| 42 | [vellum-ai/vellum-assistant](https://github.com/vellum-ai/vellum-assistant) | 1,528 | TypeScript | 12-10 | — | 7×24 工作、了解偏好、越用越好 | |
| 43 | [rociiu/talorys](https://github.com/rociiu/talorys) | 1,502 | TypeScript | 12-09 | Cloudflare | 部署在自己 Cloudflare 账号里的个人 Agent | |
| 44 | [raroque/boop-agent](https://github.com/raroque/boop-agent) | 1,397 | TypeScript | 07-13 | iMessage | Claude Agent SDK / Codex app-server，复用订阅 | [021](personal-agent/021-boop.md) |
| 45 | [SimonSchubert/Kai](https://github.com/SimonSchubert/Kai) | 1,384 | Kotlin | 12-10 | 手机 | 口袋里的 OpenClaw 替代 | |
| 46 | [poco-ai/poco-claw](https://github.com/poco-ai/poco-claw) | 1,358 | Python | 10-19 | Web + IM | 更好看、更易用的 OpenClaw 替代 | |
| 47 | [kellyvv/PhoneClaw](https://github.com/kellyvv/PhoneClaw) | 1,304 | Swift | 08-06 | iOS + Mac Gateway | 端侧模型；iPhone 配对 Mac 使用 Mac 上的 CLI | [022](personal-agent/022-phoneclaw.md) |

最近推送一列均为 2026 年。

## 周边生态（依附某个个人 Agent 的项目）

| 依附对象 | 项目 | ★ | 说明 |
|---|---|---:|---|
| OpenClaw | [VoltAgent/awesome-openclaw-skills](https://github.com/VoltAgent/awesome-openclaw-skills) | 54,191 | 技能合集 |
| OpenClaw | [NVIDIA/NemoClaw](https://github.com/NVIDIA/NemoClaw) | 23,186 | 在 NVIDIA OpenShell 中更安全地运行 OpenClaw、Hermes 等 |
| OpenClaw | [cloudflare/moltworker](https://github.com/cloudflare/moltworker) | 9,943 | 在 Cloudflare Workers 上运行 OpenClaw（原 Moltbot、Clawdbot） |
| OpenClaw | [openclaw/clawhub](https://github.com/openclaw/clawhub) | 9,583 | 官方技能与插件注册中心 |
| OpenClaw | [ValueCell-ai/ClawX](https://github.com/ValueCell-ai/ClawX) | 7,579 | OpenClaw 的桌面图形界面 |
| OpenClaw | [cft0808/edict](https://github.com/cft0808/edict) | 17,169 | 「三省六部」式多 Agent 编排 |
| OpenClaw / Hermes | [garrytan/gbrain](https://github.com/garrytan/gbrain) | 34,163 | 给 OpenClaw / Hermes 用的「大脑」 |
| OpenClaw / Hermes | [iOfficeAI/AionUi](https://github.com/iOfficeAI/AionUi) | 34,783 | 面向 OpenClaw、Hermes 和编码 CLI 的 Cowork App（ADE 调研 003） |
| OpenClaw / Hermes | [qingchencloud/clawpanel](https://github.com/qingchencloud/clawpanel) | 2,926 | 多引擎管理面板（Tauri） |
| Hermes | [nesquena/hermes-webui](https://github.com/nesquena/hermes-webui) | 19,795 | Web 与手机访问 |
| Hermes | [fathah/hermes-desktop](https://github.com/fathah/hermes-desktop) | 14,695 | 桌面伴侣 |
| Hermes | [outsourc-e/hermes-workspace](https://github.com/outsourc-e/hermes-workspace) | 6,876 | Web 工作区：聊天、终端、记忆、技能 |
| Hermes | [uzairansaruzi/hermex](https://github.com/uzairansaruzi/hermex) | 2,156 | **Swift**：原生 iPhone App |
| Hermes | [dodo-reach/hermes-desktop](https://github.com/dodo-reach/hermes-desktop) | 2,042 | **Swift**：Mac App，只走 SSH，不开端口 |
| Hermes | [kaishi00/hermes-conduit](https://github.com/kaishi00/hermes-conduit) | 821 | **Swift**：SwiftUI iOS 客户端 |
| NullClaw | [nullclaw/nullhub](https://github.com/nullclaw/nullhub) | 1,574 | 安装、配置、监控控制台 |

这些客户端说明：**热门个人 Agent 普遍只做后台和 Web，原生 Mac / iOS 客户端由社区补位**。三个 Swift 客户端都可作为 Loom iOS 端连接 loomd 的参考（尤其 dodo-reach/hermes-desktop 的「只走 SSH」）。

## 未列入排名

| 类型 | 项目 | 原因 |
|---|---|---|
| 编码 Agent | [ultraworkers/claw-code](https://github.com/ultraworkers/claw-code)（194.6k） | 名字带 claw，实为编码 Agent |
| 通用 Agent / 工作区 | [bytedance/deer-flow](https://github.com/bytedance/deer-flow)（86.3k）、[lobehub/lobehub](https://github.com/lobehub/lobehub)（86.6k）、[Mintplex-Labs/anything-llm](https://github.com/Mintplex-Labs/anything-llm)（69.1k）、[CherryHQ/cherry-studio](https://github.com/CherryHQ/cherry-studio)（54.3k）、[aaif-goose/goose](https://github.com/aaif-goose/goose)（57.5k）、[Significant-Gravitas/AutoGPT](https://github.com/Significant-Gravitas/AutoGPT)（188.4k） | 研究、团队工作区或聊天客户端，不以常驻个人助手为中心 |
| 陪伴型 | [moeru-ai/airi](https://github.com/moeru-ai/airi)（52.2k）、[Project-N-E-K-O/N.E.K.O](https://github.com/Project-N-E-K-O/N.E.K.O)（3.3k） | 以虚拟角色陪伴为主 |
| 框架与记忆层 | [letta-ai/letta](https://github.com/letta-ai/letta)（25.7k）、[mem0ai/mem0](https://github.com/mem0ai/mem0)（70.3k）、[NevaMind-AI/memU](https://github.com/NevaMind-AI/memU)（14.7k） | 供开发者构建 Agent 的组件 |
| 单一用途 | [HKUDS/Vibe-Trading](https://github.com/HKUDS/Vibe-Trading)、[elie222/inbox-zero](https://github.com/elie222/inbox-zero)、[huginn/huginn](https://github.com/huginn/huginn) 等 | 只做交易、邮件或规则自动化 |
| 闭源 | 各厂商托管的个人 Agent | 没有源码可读 |

## 详细调研范围

按星数取排名前 19，去掉 wechat-bot（以 IM 桥接为主），剩 18 个，编号 001–018；另补四个排名靠后、与 Loom 关系最近的项目：

- 019 LobsterAI（#23）：大厂出品的桌面 Cowork 形态，在本组中与 Loom 的产品形态最接近。
- 020 Moltis（#31）：单一 daemon + 原生桌面客户端，经本机、HTTPS 或 SSH 连接，与 Loom 和其 iOS 规划同构。
- 021 Boop（#44）：用 Claude Agent SDK 与 Codex app-server 驱动 Agent，复用本机 CLI 登录，与 Loom 的接入方式相同。
- 022 PhoneClaw（#47）：Swift 原生；iPhone 经 Bonjour 配对 Mac，使用 Mac 上的 CLI。

与 ADE 调研不同，个人 Agent 的文档大多在官网，仓库内多为 README。所以初查以 README 和仓库内文档为主（OpenClaw、Hermes、nanobot 读了仓库内文档），只看目录结构、不读源码实现；每篇笔记开头注明读取范围，只在文件树中看到的功能标为「目录」。

| 编号 | 星数排名 | 笔记 | 一句话 |
|---|---|---|---|
| 001 | 1 | [OpenClaw](personal-agent/001-openclaw.md) | Gateway WS 协议、设备节点；steering 跳过未开始工具的规则；审批只能收紧 |
| 002 | 2 | [Hermes Agent](personal-agent/002-hermes-agent.md) | 学习循环与技能 Curator；`/goal` 用 judge 模型判定；导入 OpenClaw / Claude / Codex |
| 003 | 3 | [nanobot](personal-agent/003-nanobot.md) | Dream 记忆整理用 git 记录可回滚；Loop 与 Runner 分层 |
| 004 | 4 | [CowAgent](personal-agent/004-cowagent.md) | 国内 IM 最全；三层记忆 + 知识图谱；手机扫码连接 |
| 005 | 5 | [AstrBot](personal-agent/005-astrbot.md) | 群聊机器人平台，3000+ 插件 |
| 006 | 6 | [QwenPaw](personal-agent/006-qwenpaw.md) | 端侧模型；Tool / File Guard、Skill Scanner；工作区检查点 |
| 007 | 7 | [Khoj](personal-agent/007-khoj.md) | 个人文档检索型；主力已转新项目 |
| 008 | 8 | [ZeroClaw](personal-agent/008-zeroclaw.md) | 风险分级自治档；SOP 引擎；工具回执 |
| 009 | 9 | [NanoClaw](personal-agent/009-nanoclaw.md) | 一个宿主进程 + 容器；Claude Agent SDK；定时任务脚本门 |
| 010 | 10 | [PicoClaw](personal-agent/010-picoclaw.md) | Go 单二进制，10 美元硬件 |
| 011 | 11 | [OpenJarvis](personal-agent/011-openjarvis.md) | 本地优先、能耗指标、预设 |
| 012 | 12 | [Leon](personal-agent/012-leon.md) | 自研 Agent 循环、生成式 UI；2.0 未发布 |
| 013 | 13 | [OpenHarness / ohmo](personal-agent/013-openharness.md) | `--dry-run` 就绪检查；ohmo 用 Claude / Codex 订阅 |
| 014 | 14 | [Octop](personal-agent/014-octop.md) | 单进程状态可重建；ACP 双向；多用户 |
| 015 | 15 | [IronClaw](personal-agent/015-ironclaw.md) | WASM 能力授权、宿主边界注入密钥、注入防护 |
| 016 | 17 | [Brigade](personal-agent/016-brigade.md) | 记忆按来源隔离；子 Agent 上限与中止级联 |
| 017 | 18 | [NullClaw](personal-agent/017-nullclaw.md) | 678 KB Zig 二进制 |
| 018 | 19 | [Nod](personal-agent/018-nod.md) | 服务端按「本次请求」做信任检查；Vault；月度花费上限 |
| 019 | 23 | [LobsterAI](personal-agent/019-lobsterai.md) | 桌面 Cowork；权限预设与 Codex 同名；产物侧栏 |
| 020 | 31 | [Moltis](personal-agent/020-moltis.md) | daemon + 原生客户端经本机 / HTTPS / SSH 连接；审批走系统通知 |
| 021 | 44 | [Boop](personal-agent/021-boop.md) | Claude Agent SDK / Codex app-server；调度者最小权限；先草稿后发送 |
| 022 | 47 | [PhoneClaw](personal-agent/022-phoneclaw.md) | Swift；Bonjour 配对 Mac 使用 Mac 上的 CLI |

星数排名 16、20–22 未详细调研：16 的原因见上；20–22（openhanako、openfuse、linger）留待下一轮。
