# Harness 调研：GitHub 星数排名

> 2026-12-14 补查　[逐款功能、架构与资料范围](products.md) · [按主题查原文](sources.html) · [开发参考](README.md)。沿用初查的产品样本与星数，已核实的功能项按新证据更新。

2026-12-10。状态：**排名与 19 个项目的详细调研已完成**。每个项目一篇笔记，按星数编号 001–019，放在 [harness/](harness/) 下；功能分层、接入路线和逐项目功能见 [Harness 功能报告](harness-feature-report.md)；本文末尾是[跨项目功能矩阵](#跨项目功能矩阵)和[对 Loom 的启示](#对-loom-的启示)。

## 范围与方法

**harness** 在此指 Agent 本身：拥有模型调用循环、工具执行、权限与会话的那一层，例如 Codex、OpenCode、pi。它们正是 [ADE](ade-products.md) 和 Loom 所托管的对象。只做 GUI 外壳、不拥有 Agent 循环的产品归入 ADE 调研。

收录条件：

1. 源码公开，且仓库没有归档或声明停止维护。
2. 自己拥有 Agent 循环（分支、封装也算，但需在笔记中注明底座）。
3. 2026-12-10 当天 GitHub 星数 8000 以上。

候选来自用户点名的项目（Codex、OpenCode、pi、oh-my-pi、DeepSeek 系列）、[ADE 调研](ade-products.md) 中被各 ADE 接入的 Agent、各 harness 文档里互相提到的项目，以及 `coding agent`、`agent harness` 等检索。星数、语言、许可证、最近推送和归档状态用 GitHub API 在同一天统一取值，固定提交见各笔记。星数只反映热度，不代表与 Loom 的相关度。

用户提到的名称与仓库的对应：「Pai」= [pi](harness/005-pi.md)；「OMP」= [oh-my-pi](harness/013-oh-my-pi.md)；「DeepSeek 系列」= [Codewhale](harness/012-codewhale.md)（原 DeepSeek-TUI，默认模型为 DeepSeek）。OpenClaw 与 Hermes Agent 是通用个人助理，在 [个人 Agent 调研](personal-agent-products.md) 中有更完整的笔记；本调研只看它们作为 harness 的一面（运行时、对外接口、回合控制）。另把名字相近、同为 harness 的 [Deep Agents](harness/014-deepagents.md) 和 pi 系的 [OmO](harness/009-oh-my-openagent.md) 一并收录。

## 排名

| # | 项目 | ★ | 语言 | 许可证 | 类型 | 简介 |
|---|---|---:|---|---|---|---|
| 001 | [openclaw/openclaw](harness/001-openclaw.md) | 395,964 | TypeScript | MIT | 通用助理 | 个人 AI 助理，Gateway + 20 多个 IM 渠道，运行时可换 |
| 002 | [NousResearch/hermes-agent](harness/002-hermes-agent.md) | 270,057 | Python | MIT | 通用助理 | 自我改进的 Agent，技能从经验中生成 |
| 003 | [anomalyco/opencode](harness/003-opencode.md) | 232,263 | TypeScript | MIT | 编码 | 开源编码 Agent，服务优先，原 sst/opencode |
| 004 | [openai/codex](harness/004-codex.md) | 137,864 | Rust | Apache-2.0 | 编码 | OpenAI 终端编码 Agent，app-server |
| 005 | [earendil-works/pi](harness/005-pi.md) | 126,580 | TypeScript | MIT | 编码 / 底座 | 最小可扩展 harness，原 badlogic/pi-mono |
| 006 | [google-gemini/gemini-cli](harness/006-gemini-cli.md) | 109,873 | TypeScript | Apache-2.0 | 编码 | 现只面向企业版，个人用户已迁往 Antigravity CLI |
| 007 | [OpenHands/OpenHands](harness/007-openhands.md) | 95,297 | TS + Python | MIT | 编码 → ADE | 主仓库已成 Agent Canvas，Agent 在 SDK 仓库 |
| 008 | [cline/cline](harness/008-cline.md) | 72,166 | TypeScript | Apache-2.0 | 编码 | 一个内核：SDK、CLI、IDE、桌面 |
| 009 | [code-yeongyu/oh-my-openagent](harness/009-oh-my-openagent.md) | 71,445 | TypeScript | SUL-1.0 | 编排 | OmO，运行在 pi 分支 senpi 上 |
| 010 | [aaif-goose/goose](harness/010-goose.md) | 57,511 | Rust | Apache-2.0 | 通用 + 组件 | goose + oi-kit，原 block/goose |
| 011 | [Aider-AI/aider](harness/011-aider.md) | 50,419 | Python | Apache-2.0 | 编码 | 终端结对编程；2026-05-22 后无提交 |
| 012 | [codewhale-hq/Codewhale](harness/012-codewhale.md) | 41,234 | Rust | MIT | 编码 | 原 DeepSeek-TUI，默认 DeepSeek |
| 013 | [can1357/oh-my-pi](harness/013-oh-my-pi.md) | 40,913 | TS + Rust | MIT | 编码 | pi 分支，电池全配 |
| 014 | [langchain-ai/deepagents](harness/014-deepagents.md) | 31,931 | Python | MIT | 库 + 编码 | LangGraph 上的 harness，附 `dcode` |
| 015 | [QwenLM/qwen-code](harness/015-qwen-code.md) | 31,270 | TypeScript | Apache-2.0 | 编码 | 通义 Qwen 终端 Agent，源自 Gemini CLI |
| 016 | [charmbracelet/crush](harness/016-crush.md) | 29,326 | Go | FSL-1.1-MIT | 编码 | Charm 终端 Agent，LSP、客户端-服务端 |
| 017 | [Kilo-Org/kilocode](harness/017-kilocode.md) | 28,267 | TypeScript | MIT | 编码 | OpenCode 分支 + IDE |
| 018 | [SWE-agent/mini-swe-agent](harness/018-mini-swe-agent.md) | 10,482 | Python | MIT | 评测基线 | 约 100 行的极简 Agent |
| 019 | [MoonshotAI/kimi-code](harness/019-kimi-code.md) | 8,403 | TypeScript | MIT | 编码 | Kimi Code CLI，接替已归档的 kimi-cli |

### 未收录

| 项目 | ★ | 原因 |
|---|---:|---|
| [anthropics/claude-code](https://github.com/anthropics/claude-code) | 158,816 | 仓库不含源码。Loom 已经接入，可对照其公开文档 |
| [zed-industries/zed](https://github.com/zed-industries/zed) | 96,665 | 编辑器，Agent 是其中一部分；它是 ACP 的发起方 |
| [continuedev/continue](https://github.com/continuedev/continue) | 36,652 | README 声明不再维护、仓库只读（发布 2.0.0 后） |
| [RooCodeInc/Roo-Code](https://github.com/RooCodeInc/Roo-Code) | 24,226 | 已归档 |
| [github/copilot-cli](https://github.com/github/copilot-cli) | 11,558 | 仓库不含 Agent 源码 |
| [MoonshotAI/kimi-cli](https://github.com/MoonshotAI/kimi-cli) | 11,386 | 已归档，由 019 接替 |
| [mistralai/mistral-vibe](https://github.com/mistralai/mistral-vibe) | 5,612 | 低于 8000 星 |
| [iflow-ai/iflow-cli](https://github.com/iflow-ai/iflow-cli) | 5,064 | 低于 8000 星，仓库无 Agent 源码，2026-03 后无推送 |
| [superagent-ai/grok-cli](https://github.com/superagent-ai/grok-cli) | 3,528 | 低于 8000 星 |
| [OpenHands/software-agent-sdk](https://github.com/OpenHands/software-agent-sdk) | 1,484 | 已并入 007 笔记 |
| Antigravity CLI、Cursor CLI、Factory Droid、Amp | — | 闭源 |

## 跨项目功能矩阵

● 具备 · ◐ 部分 · 空白为未见。完整编码与出处见[功能报告第 5 节](harness-feature-report.md#5-附加功能哪些-harness-具备)。

| # | harness | 子 Agent | 计划 | 引导 / 排队 | 撤销 | 分叉 | 目标 | Hooks | 技能 | 审批规则 | OS 沙箱 | 模型审核 | worktree | 评审 | 用量 | ACP | 其他宿主接口 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 001 | OpenClaw | ● | | ● | | | ● | | ● | ● | | ● | ● | | ● | | Gateway RPC、MCP 服务 |
| 002 | Hermes | ● | | | ● | ● | | ● | ● | | | | ● | | | ● | JSON-RPC、HTTP |
| 003 | OpenCode | ● | ● | | ● | | | | ● | ● | | | ● | | ● | ● | HTTP + SDK、JSON |
| 004 | Codex | ◐ | ● | ● | ● | ● | ● | ● | ● | ● | ● | ● | ◐ | ● | ● | | app-server、JSON、MCP 服务 |
| 005 | pi | | | ● | | ● | | ● | ● | | | | | | | | RPC、JSON、SDK |
| 006 | Gemini CLI | ● | ● | ● | ● | | | ● | ● | ● | ● | | ● | | | ● | JSON |
| 007 | OpenHands | | | | | | | | | | ◐ | | | | | | REST、SDK |
| 008 | Cline | ● | ● | | ● | | | ● | ● | | | | | | | ● | NDJSON、SDK |
| 009 | OmO | ● | ● | | | | | | | | | ◐ | | | | | ？ |
| 010 | goose | ● | | | | | | ● | ● | ● | ◐ | | | | | ● | oi-kit |
| 011 | Aider | | | | ● | | | | | | | | | | | | — |
| 012 | Codewhale | ● | ● | | ● | | ● | ● | ● | ● | ● | ● | | ● | ● | ● | HTTP Runtime API、JSON |
| 013 | oh-my-pi | ● | | ● | | | | | | | | ◐ | ● | ● | | ● | RPC、SDK |
| 014 | Deep Agents | ● | | | | | | ● | ● | | ◐ | | | | ● | ● | 库 |
| 015 | Qwen Code | ● | ● | | | | ● | ● | ● | | ● | | ● | | | ● | HTTP + SSE、SDK |
| 016 | Crush | | | | | | | ● | ● | ● | | | | | | | HTTP API |
| 017 | Kilo Code | | ● | | | | | | | | | | | ● | | ● | Kilo SDK |
| 018 | mini-swe-agent | | | | | | | | | | ◐ | | | | | | 库 |
| 019 | Kimi Code | ● | ● | | | ● | | ● | ● | | | | ● | ● | | ● | stream-json |
| — | **Loom（宿主侧）** | — | ◐ Research | ◐ 排队 | | | | ◐ 终端页 | — | | — | ● | | | ● | ● | Unix socket |

## 对 Loom 的启示

按与 Loom 现有架构（loomd + Unix socket + SQLite；Codex app-server / Claude stream-json / ACP）的契合度和用户价值排序。与 [ADE 调研的启示](ade-products.md#对-loom-的启示) 中第 2、3、6、7 条互相印证，这里给出 harness 一侧已经提供的接口。

1. **按本机 Codex 的协议能力逐项接入**。`turn/steer` 与 `thread/queue/*`（引导与排队）、`thread/fork`、`thread/revert`（只改分页对话历史）、`thread/goal/*`、`review/start`、`turn/diff/updated`（本回合改动）、`thread/tokenUsage/updated` 与 `account/rateLimits/read`（用量与额度）、`thread/compact/start`。Loom 的 Codex 适配器已建立会话，实验队列仍需在初始化时协商 `capabilities.experimentalApi`，不支持时回到本机待发。（004）
2. **把通用 ACP 做成主要扩展点**。19 个里有 11 个提供 ACP 服务端：Hermes、OpenCode、Gemini CLI、Cline（`--acp`）、goose、Codewhale（`serve --acp`）、oh-my-pi、Deep Agents（`dcode`）、Qwen Code（`qwen --acp`）、Kilo Code（`kilo acp`）、Kimi（`kimi acp`）。建议：在 ACP 发现列表里预置这些启动命令；写一张各 harness 的 ACP 能力对照表（会话加载、分叉、权限请求、模型列表、取消），按能力隐藏或降级 Loom 的入口。（第 3 节）
3. **定义 Queue 与 Steer 两种中途消息**。（2026-12-13 已实现 loomd 本地的下一轮排队，Steer 待做。）语义参考 pi：steering 在当前 assistant 回合后进入，follow-up 在 Agent 做完后进入，中止时排队消息退回输入框。实现 steer 时采用 OpenClaw 的边界规则：已开始的工具调用跑完，未开始的串行调用跳过并补上合成结果。Codex 在完成能力协商后映射到 `turn/steer` 与 `thread/queue/*`；ACP 不支持时降级为排队。（001、004、005）
4. **撤销与改写早先回合**。交互参考 OpenCode：`/undo` 暂存撤销时已经恢复受影响的文件并把原提示放回输入框。提交新提示前可用 `/redo` 取消。改写更早的回合参考 Hermes 的分级确认：改上一条直接做，截掉多个回合要额外确认。Codex 的 `thread/revert` 只恢复持久化分页线程的对话前缀。文件恢复另看 [Morph Code 的私有对象库](ade/018-morph-code.md)。（002、003、004）
5. **审批规则**。规则形态参考 OpenCode 的 `{action, resource, effect}` 有序列表（最后匹配生效）；规则文件带示例并在加载时校验，参考 Codex execpolicy 的 `match` / `not_match`；审批卡片增加「本会话放行同类」，参考 Codewhale 的 `a`；档位说明按「什么情况下仍要问」来写，参考 Kimi。（003、004、012、019）
6. **回合摘要与成本**。每回合列出改动文件、执行的命令、网络与 MCP 调用、子 Agent、审批与失败，参考 Codewhale 的回执；价格未知时显示「未知」而不是 0。Codex 用 token 通知，其他 Agent 从协议事件汇总。（004、012）
7. **目标与自动继续要由外部判定**。若做「直到完成」，完成与否由独立验证者判定，并设 token 与次数上限，参考 Qwen Code 的 `/goal`；Codex 可直接用 `thread/goal/*`。（004、015）
8. **给下一回合附带上下文**。参考 Crush：宿主把选中文本、当前文件或备注交给 Agent，随下一条提示送达，不触发运行、不写进聊天。适合 Loom 从 Research 引用或终端页把内容带进 Chat。（016）
9. **Research 的上下文准备**。只读 Research 可以借鉴 Aider 的仓库地图（tree-sitter 符号 + 图排序），先给 Agent 仓库轮廓再提问。（011）
10. **接入候选**。在 Codex、Claude、OpenCode 之外，按「ACP 成熟度 × 用户量」排序，建议先验证 Kimi Code、Cline、Codewhale、oh-my-pi；pi 本身没有权限系统，宜经 oh-my-pi 的 ACP 或写 RPC 适配器时由 Loom 负责审批。Gemini CLI 个人用户已迁走，Aider 维护放缓，优先级低。

不宜照搬的做法：

- 默认全部授权或「仓库内编辑自动应用」作为新会话默认档（OpenCode `build`、Kimi `--auto`、OpenHands 无沙箱安装）；Loom 保持「问我」为默认。
- 默认开启遥测（Codewhale）。
- 公网中继共享会话（oh-my-pi `/collab`）。
- 复制非 OSI 许可证项目的代码：OmO（SUL-1.0）、Crush（FSL-1.1-MIT，两年内限制竞争性使用）。
- 自我修改技能与记忆的「学习循环」（Hermes、OmO），会让同一问题的回答不可复现，与只读 Research 的目标冲突。
