# 产品手册与资料覆盖

2026-12-14　[调研导读](README.md) · [按原文主题检索](sources.html) · [资料缺口](#资料缺口)

每个产品有两条阅读路线。想理解用户怎样做事，先读笔记中的功能表，再看原有功能清单和对比。想知道怎样实现，从运行路径顺着源码入口进入相应模块。单个深挖案例放在产品说明之后。

- **范围**　沿用原来入选详细调研的 58 个产品和本机专题的 3 个产品。OpenClaw、Hermes 各有运行时与个人助手两篇。OpenHands 的 SDK 单列资料，不另算产品。Herdr 的源码范围为公开的 herdr-core。
- **正文处理**　对已有目录逐项获取原文并自动提取主题，再按功能链路选读说明和源码。功能表梳理核心路径，后面的分类清单补充其他功能。没有对每个子功能逐一验证。下表为取得非空文本的条目数与目录条目数，译本、重复页面、设计稿和开发文档未去重。数字只衡量资料获取范围，不能代表逐页精读进度、功能覆盖率或实测通过率。没有列出官网数的产品使用项目仓库内的指南和说明。
- **笔记引用范围**　每个产品有五组功能说明，表内链接是相应资料入口。功能表所列资料共 349 项，架构段落列出 406 个不同源码入口，部分内容来自原笔记已有证据。没有逐页精读全部资料，也没有逐款安装测试。公司托管后台、未公开客户端和特定账号可见功能，只记录公开契约。
- **使用检索页**　主题来自对标题、路径与正文的自动匹配，最多展示五项，仅用于定位。可筛选“功能表引用”直接找到笔记采用的资料，或查看“无可用正文”。不具备对应功能的说明、限制和历史讨论也可能命中同一标签。
- **版本**　源码以产品笔记顶部所列提交为基准，官网页面可能对应其他版本。新增三篇 ADE 补充笔记不改原 19 款 ADE 的排名与编号。最新提交或其他版本要重新核对。

## ADE 工作台

| 产品笔记 | 本篇功能范围 | 仓库正文 | 官网正文 | 源码入口 | 资料检索 |
|---|---|---:|---:|---:|---|
| [T3 Code](ade/001-t3code.md) | 项目和环境、开工与移交、执行与协作、检查与交付、周期任务 | 135/135 | — | 7 | [检索](sources.html#a01) |
| [Warp](ade/002-warp.md) | 日常终端、知识与复用、委派与观察、评审和团队、无人值守 | 723/723 | 18/18 | 7 | [检索](sources.html#a02) |
| [AionUi](ade/003-aionui.md) | 接入与配置、单聊生命周期、协作与资料、计划和渠道、扩展与运维 | 105/115 | — | 7 | [检索](sources.html#a03) |
| [cmux](ade/004-cmux.md) | 组织工作、关注与操作、Agent 协作、自动化、远端与恢复 | 547/547 | 60/61 | 6 | [检索](sources.html#a04) |
| [Vibe Kanban](ade/005-vibe-kanban.md) | 从需求开始、准备环境、执行与接管、评审和交付、维护 | 91/91 | 59/59 | 7 | [检索](sources.html#a05) |
| [Happy](ade/006-happy.md) | 设备与会话、本地和远程交替、事件流、附件与隐私、语音和协作 | 171/171 | 93/94 | 7 | [检索](sources.html#a06) |
| [opcode（原 Claudia）](ade/007-opcode.md) | 浏览项目、自定义 Agent、管理上下文、版本与成本、入口与限制 | 7/7 | — | 7 | [检索](sources.html#a07) |
| [Paradev（原 Superset）](ade/008-paradev.md) | 启动方式、开发环境、日常操作、续接与换人、自动化 | 586/586 | 96/96 | 7 | [检索](sources.html#a08) |
| [Plannotator](ade/009-plannotator.md) | 计划审阅、内容批注、代码与引导评审、收件箱、例行任务 | 327/327 | — | 7 | [检索](sources.html#a09) |
| [cc-haha](ade/010-cc-haha.md) | 开始工作、执行与追踪、扩展与记忆、定时运行、跨设备 | 307/307 | 2/116，另 114 项对应仓库 | 7 | [检索](sources.html#a10) |
| [Agent Orchestrator（Orchestrator.inc）](ade/011-agent-orchestrator.md) | 配置项目、接续现有工作、交付控制、人工接管、本机与云端 | 251/251 | 55/55 | 7 | [检索](sources.html#a11) |
| [CloudCLI（Claude Code UI）](ade/012-cloudcli.md) | 发现与登录、发送与插话、长历史、工具和交付、持续工作 | 29/29 | 37/37 | 7 | [检索](sources.html#a12) |
| [OpenChamber](ade/013-openchamber.md) | 工作入口、并行比较、综合结果、权限、交付与自动化 | 1450/1450 | — | 5 | [检索](sources.html#a13) |
| [HumanLayer（CodeLayer / Riptide）](ade/014-humanlayer.md) | 组织目标、选择流程、准备环境、团队反馈、自动会话 | 262/262 | — | 7 | [检索](sources.html#a14) |
| [Ekko Studio](ade/015-ekko-studio.md) | 单聊与群聊、编码工具、流程画布、运行控制、扩展与渠道 | 188/188 | — | 8 | [检索](sources.html#a15) |
| [Claude Squad](ade/016-claude-squad.md) | 新建、观察、接管、交付、恢复 | 5/5 | — | 7 | [检索](sources.html#a16) |
| [ThinkRail](ade/017-thinkrail.md) | 工作区所有权、运行、上下文与委派、规格与交付、扩展与持久化 | 235/235 | — | 7 | [检索](sources.html#a17) |
| [Morph Code](ade/018-morph-code.md) | 起步、并行处理、授权与观察、验证修改、交付 | 1/1 | — | 7 | [检索](sources.html#a18) |
| [Open Island（open-vibe-island）](ade/019-open-vibe-island.md) | 接入、观察、审批与提问、跳回现场、运维 | 43/43 | — | 7 | [检索](sources.html#a19) |

## 终端与跨设备工作台

| 产品笔记 | 本篇功能范围 | 仓库正文 | 官网正文 | 源码入口 | 资料检索 |
|---|---|---:|---:|---:|---|
| [Herdr Core](ade/herdr-core.md) | 启动与观察、模板与委派、协作避让、跨机器、恢复 | 15/15 | 4/4 | 7 | [检索](sources.html#x01) |
| [Orca](ade/orca.md) | 项目边界、Agent 入口、验证、恢复与远端、自动化 | 256/256 | 143/143 | 6 | [检索](sources.html#x02) |
| [Paseo](ade/paseo.md) | 环境与配置档、并行工作、检查和接管、插件、自动化与集成 | 331/331 | 81/81 | 5 | [检索](sources.html#x03) |

## Harness 与执行底座

| 产品笔记 | 本篇功能范围 | 仓库正文 | 官网正文 | 源码入口 | 资料检索 |
|---|---|---:|---:|---:|---|
| [OpenClaw](harness/001-openclaw.md) | 接收请求、装配回合、执行与控制、能力边界、主动运行 | 2579/2579 | 1491/1491 | 6 | [检索](sources.html#h01) |
| [Hermes Agent](harness/002-hermes-agent.md) | 选择入口、执行一轮、长期学习、工具选择、计划 | 1568/1568 | — | 8 | [检索](sources.html#h02) |
| [OpenCode](harness/003-opencode.md) | 初始化、工具和权限、连续对话、撤销与恢复、外部集成 | 2370/2370 | 77/77 | 7 | [检索](sources.html#h03) |
| [Codex](harness/004-codex.md) | 选择接口、对话控制、工具与授权、上下文与协作、重连和管理 | 168/168 | 209/209 | 7 | [检索](sources.html#h04) |
| [pi](harness/005-pi.md) | 准备输入、执行与追问、历史结构、压缩、扩展和分发 | 274/274 | — | 6 | [检索](sources.html#h05) |
| [Gemini CLI](harness/006-gemini-cli.md) | 启动和组织配置、添加能力、隔离与审批、检查点、外部调用 | 170/170 | — | 7 | [检索](sources.html#h06) |
| [OpenHands](harness/007-openhands.md) | 选择后端、工作界面、运行类型、隔离与续接、自动化和扩展 | 88/88 | 561/561 | 6 | [检索](sources.html#h07) |
| [OpenHands SDK](harness/007-openhands.md) | 会话引擎、压缩、审批、工具、工作区 | 141/141 | — | 5 | [检索](sources.html#s07) |
| [Cline](harness/008-cline.md) | 任务、规划与实施、文件恢复、团队、调度 | 289/290 | 115/115 | 6 | [检索](sources.html#h08) |
| [OmO（Oh My OpenAgent）](harness/009-oh-my-openagent.md) | 发行形态、模型分配、目标与计划、并行与团队、监督 | 641/641 | — | 6 | [检索](sources.html#h09) |
| [goose](harness/010-goose.md) | 选择环境、权限、可复用任务、并行委派、异常与自动化 | 384/384 | 179/179 | 6 | [检索](sources.html#h10) |
| [Aider](harness/011-aider.md) | 准备上下文、模式、修改落地、验证、交付与脚本 | 148/148 | 84/84 | 6 | [检索](sources.html#h11) |
| [Codewhale（原 DeepSeek-TUI）](harness/012-codewhale.md) | 选择载体、执行许可、任务编排、长任务、远程运行 | 394/394 | — | 5 | [检索](sources.html#h12) |
| [oh-my-pi（omp）](harness/013-oh-my-pi.md) | 项目环境、编辑、权限、协作、续接与宿主 | 845/845 | 59/59 | 7 | [检索](sources.html#h13) |
| [Deep Agents](harness/014-deepagents.md) | 组装 Agent、文件工作、知识管理、委派、交互与隔离 | 162/162 | 36/36 | 6 | [检索](sources.html#h14) |
| [Qwen Code](harness/015-qwen-code.md) | 调用入口、权限模式、跨会话信息、协作与渠道、断线与续接 | 3606/3606 | — | 9 | [检索](sources.html#h15) |
| [Crush](harness/016-crush.md) | 共享边界、生命周期、上下文、工具与权限、扩展与通知 | 94/94 | 54/54 | 6 | [检索](sources.html#h16) |
| [Kilo Code](harness/017-kilocode.md) | 使用入口、检索与编辑、工具授权、远端计算、宿主接入 | 470/470 | 212/212 | 8 | [检索](sources.html#h17) |
| [mini-swe-agent](harness/018-mini-swe-agent.md) | 构造任务、循环、运行环境、评测、复盘 | 62/62 | 50/50 | 6 | [检索](sources.html#h18) |
| [Kimi Code CLI](harness/019-kimi-code.md) | 会话与偏好、并行开发、权限、远控、宿主和扩展 | 402/402 | — | 7 | [检索](sources.html#h19) |

[OpenClaw 个人助手篇](personal-agent/001-openclaw.md)与 [Hermes 个人助手篇](personal-agent/002-hermes-agent.md)另列长期使用视角，共用检索目录。

## 个人 Agent

| 产品笔记 | 本篇功能范围 | 仓库正文 | 官网正文 | 源码入口 | 资料检索 |
|---|---|---:|---:|---:|---|
| [nanobot](personal-agent/003-nanobot.md) | 首次使用、对话和并发、自动化、记忆、扩展 | 125/125 | 9/9 | 6 | [检索](sources.html#p03) |
| [CowAgent](personal-agent/004-cowagent.md) | 安装和多端、面向访客、知识与记忆、协作入口、迁移 | 358/358 | 112/112 | 6 | [检索](sources.html#p04) |
| [AstrBot](personal-agent/005-astrbot.md) | 连接平台、技能与插件、工具扩展、知识和历史、管理与开放 | 507/508 | 246/252 | 7 | [检索](sources.html#p05) |
| [QwenPaw](personal-agent/006-qwenpaw.md) | 入口和角色、历史展开、网页与委派、审批与自动化、实例管理 | 445/445 | — | 7 | [检索](sources.html#p06) |
| [Khoj](personal-agent/007-khoj.md) | 资料接入、搜索、对话与联网、记忆和身份、自动化 | 65/65 | 46/46 | 6 | [检索](sources.html#p07) |
| [ZeroClaw](personal-agent/008-zeroclaw.md) | 配置组合、多角色、技能与渠道、明确流程、异常与运维 | 281/281 | 209/209 | 6 | [检索](sources.html#p08) |
| [NanoClaw](personal-agent/009-nanoclaw.md) | 管理面、消息隔离、启动和接管、任务和投递、定制与升级 | 190/190 | 57/57 | 7 | [检索](sources.html#p09) |
| [PicoClaw](personal-agent/010-picoclaw.md) | 身份和模型、中途纠正、子回合、主动运行、学习 | 245/245 | 68/68 | 7 | [检索](sources.html#p10) |
| [OpenJarvis](personal-agent/011-openjarvis.md) | 模型与执行、任务链路、资料、技能与隐私、评估与学习 | 115/115 | 710/715 | 6 | [检索](sources.html#p11) |
| [Leon](personal-agent/012-leon.md) | 模式、技能和工具、客户端、资料与身份、主动研究 | 33/33 | — | 7 | [检索](sources.html#p12) |
| [OpenHarness / ohmo](personal-agent/013-openharness.md) | 两个入口、脚本和复现、对话与附件、协作、个性化 | 21/21 | — | 7 | [检索](sources.html#p13) |
| [Octop](personal-agent/014-octop.md) | 个人与家庭、同步求助、异步协作、专家团队、常驻与扩容 | 610/610 | — | 5 | [检索](sources.html#p14) |
| [IronClaw](personal-agent/015-ironclaw.md) | 启动与部署、能力装配、执行边界、持续运行、诊断与隐私 | 828/828 | — | 7 | [检索](sources.html#p15) |
| [Brigade](personal-agent/016-brigade.md) | 个人与团队、可靠显示、记忆、工具和渠道、迁移 | 88/88 | — | 7 | [检索](sources.html#p16) |
| [NullClaw](personal-agent/017-nullclaw.md) | 运行方式、外部接入、渠道扩展、记忆与资源、后台工作 | 56/56 | — | 7 | [检索](sources.html#p17) |
| [Nod](personal-agent/018-nod.md) | 应用接入、文件与电脑、工具选择、审批与交付、部署与复盘 | 141/141 | — | 5 | [检索](sources.html#p18) |
| [LobsterAI](personal-agent/019-lobsterai.md) | 工作入口、交付物、连续工作、计划与渠道、版本辨识 | 421/421 | — | 6 | [检索](sources.html#p19) |
| [Moltis](personal-agent/020-moltis.md) | 客户端与身份、消息入口、运行与工具、历史和压缩、恢复 | 471/471 | — | 7 | [检索](sources.html#p20) |
| [Boop](personal-agent/021-boop.md) | 沟通入口、执行分工、草稿与自动化、长期资料、可选本地能力 | 32/32 | — | 4 | [检索](sources.html#p21) |
| [PhoneClaw](personal-agent/022-phoneclaw.md) | 首次启动、输入与互动、技能、多步任务、远程推理 | 250/250 | — | 7 | [检索](sources.html#p22) |

## 资料缺口

仓库 26,214 个路径中有 26,202 个非空文本。官网 5,359 条记录中有 5,232 条取得文本，另有 114 个 cc-haha 前端路由对应同名仓库文档，按仓库版归类，未确认其与在线构建逐字一致。剩余 25 条没有可供提取的独立正文。下列记录可在检索页选择“无可用正文”定位。

| 产品 | 受影响的条目 | 本次处理 |
|---|---|---|
| [AionUi](sources.html#a03) | 10 个 PRD 子目录的 README 空文件 | 按实际场景文档和客户端实现核对 |
| [Cline](sources.html#h08) | VS Code 子项目 README 空文件 | 用仓库 docs 和 IDE 入口，未将 SDK 专有功能推给 IDE |
| [AstrBot](sources.html#p05) | 一份空白旧英文沙箱页，官网六个旧入口或迁移提示 | 对照新版技能、沙箱和平台指南。检索时可按有效文档路径查找 |
| [cmux](sources.html#a04) | main-thread.md 返回 404 | 未使用该页作行为依据 |
| [Happy](sources.html#a06) | 模型基准页只显示加载状态 | 不据此比较模型表现 |
| [OpenJarvis](sources.html#p11) | 五个 API 分类或缩写占位页 | 使用具体模块的参考页与源码 |

这里按已知资料清单统计。未在清单中的站外手册、需要登录的资料和没有公开实现的服务仍可能存在。固定版本能证明当时的实现，不能保证本机已安装版本或其他版本有相同能力。
