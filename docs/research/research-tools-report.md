# 研究工具功能报告

2026-12-23。对照 15 个研究工具：6 个托管产品按官方说明，9 个开源项目按固定提交的文档与源码。没有登录托管产品实测。[资料库数据](research-tools.library.json) · [调研导读](README.md)

**结论**

- **主流程已经一致：** 先明确问题和计划，后台运行并显示步骤，最后给出带引用的报告。调研时 Loom 有后半段、缺前半段，现已补上（见第 4 节）。
- **值得采用的有四项：** 开始前的计划（R02）、限定来源（R08）、目录与来源列表（R13、R14）、能反复查的对照数据（R15、R20）。
- **引用核对是 Loom 的长处：** 多数工具的引用只到网页。Loom 的文件引用能打开原文行，还会标出之后的改动。只有 Gemini Notebook、Elicit、SurfSense 和 PaperQA2 做到同样细。
- **不跟进：** 音频、幻灯片、分享与来源质量评分。它们不服务于“调研后决定怎么改软件”这件事。

## 1. 产品

| 产品 | ★ | 类型 | 特点 |
|---|---|---|---|
| [ChatGPT deep research](https://chatgpt.com) | 托管 | 通用调研 | 先给可编辑计划，运行中可打断，结果是带目录和来源区的全屏报告 |
| [Gemini Deep Research](https://gemini.google.com) | 托管 | 通用调研 | 先确认计划，离开页面也继续，结果进入 Canvas 后可转成音频或文档 |
| [Claude Research](https://claude.ai) | 托管 | 通用调研、多 Agent | 主 Agent 定计划并派出并行子 Agent，由单独的引用 Agent 标注出处 |
| [Gemini Notebook（原 NotebookLM）](https://notebooklm.google.com) | 托管 | 资料库、问答 | 只依据所选来源回答；同一批来源可以变成数据表、思维导图和音频 |
| [Perplexity Deep Research](https://www.perplexity.ai) | 托管 | 通用调研、搜索 | 几分钟内反复搜索并自行修正计划，强调速度 |
| [Elicit](https://elicit.com) | 托管 | 学术、数据表 | 把文献调研做成一张表：每篇论文一行，每个问题一列，每格都能查到依据 |
| [GPT Researcher](https://github.com/assafelovic/gpt-researcher) | 31,305 | 通用调研、多 Agent、Python | 规划者拆问题、执行者并行抓取，再汇总成长报告 |
| [STORM / Co-STORM](https://github.com/stanford-oval/storm) | 32,085 | 通用调研、多 Agent、Python | 从多个视角提问，先成提纲再写长文；Co-STORM 让用户加入讨论 |
| [Open Deep Research](https://github.com/langchain-ai/open_deep_research) | 12,668 | 通用调研、多 Agent、Python、已归档 | LangGraph 参考实现，仓库已归档 |
| [DeerFlow](https://github.com/bytedance/deer-flow) | 86,740 | 通用调研、多 Agent、Python、Harness | 第 2 版改为通用 Agent 底座，调研由技能完成 |
| [Local Deep Research](https://github.com/LearningCircuit/local-deep-research) | 9,872 | 通用调研、本地、学术、Python | 可完全在本地运行，来源评估与后续更新做得最全 |
| [Open Notebook](https://github.com/lfnovo/open-notebook) | 43,145 | 资料库、问答、本地、TypeScript | 自托管的笔记本：逐个来源决定给模型看多少 |
| [SurfSense](https://github.com/MODSetter/SurfSense) | 17,561 | 资料库、本地、桌面、Python | 本地桌面应用：左边资料，中间对话，右边引用与成品 |
| [PaperQA2](https://github.com/Future-House/paper-qa) | 9,820 | 学术、CLI、Python | 面向论文的证据检索：先给每段证据打分，再据此作答 |
| [Vane（原 Perplexica）](https://github.com/ItzCrazyKns/Vane) | 38,653 | 搜索、本地、TypeScript | 自托管的答案引擎：过程和来源都摊开显示 |

星数取自 2026-12-23 的 GitHub 页面。未细读的同类项目：Alibaba-NLP/DeepResearch、dzhng/deep-research、onyx、morphic。khoj 见[个人 Agent 调研](personal-agent-products.md)。

## 2. 功能对照

✓ 具备 · 部分 · ✗ 官方说明没有 · 空白为未见说明。每一格的做法与出处在[资料库数据](research-tools.library.json)中，可在 Loom 的“资料库”里逐个查看。

| 编码 | 功能 | ChatGPT | Gemini | Claude | Gemini Notebook | Perplexity | Elicit | **Loom** |
|---|---|---|---|---|---|---|---|---|
| R01 | 开始前追问 | ✓ |  |  |  |  |  |  |
| R02 | 可修改的调研计划 | ✓ | ✓ |  |  | ✗ | ✓ | ✓ |
| R03 | 实时进度与步骤 | ✓ |  |  |  | ✓ |  | ✓ |
| R04 | 运行中调整或中断 | ✓ |  |  |  |  | ✓ | 部分 |
| R05 | 后台运行与完成通知 |  | ✓ |  | ✓ |  |  | ✓ |
| R06 | 并行子 Agent |  |  | ✓ |  |  |  |  |
| R07 | 本地文件、项目资料 | ✓ | ✓ |  | ✓ |  | ✓ | ✓ |
| R08 | 限定网站或来源类型 | ✓ | 部分 |  | ✓ |  | ✓ | ✓ |
| R09 | 连接器、MCP | ✓ | ✓ | ✓ |  |  |  |  |
| R10 | 来源评估 |  |  |  |  |  |  | 部分 |
| R11 | 行内引用 | ✓ |  | ✓ | ✓ | ✓ |  | ✓ |
| R12 | 引用原文摘录 |  |  |  | ✓ |  | ✓ | ✓ |
| R13 | 目录导航 | ✓ |  |  |  |  |  | ✓ |
| R14 | 来源列表 | ✓ |  |  | ✓ |  |  | ✓ |
| R15 | 对照表、数据表 |  |  |  | ✓ |  | ✓ | ✓ |
| R16 | 思维导图 |  |  |  | ✓ |  |  |  |
| R17 | 其他形式 |  | ✓ |  | ✓ |  |  |  |
| R18 | 报告追问 |  |  |  | ✓ |  | ✓ | ✓ |
| R19 | 编辑、改写报告 |  |  |  |  |  |  |  |
| R20 | 资料库与复用 |  | 部分 |  | ✓ |  | ✓ | ✓ |
| R21 | 导出 | ✓ | ✓ |  |  | ✓ | ✓ | ✓ |
| R22 | 分享 |  | ✓ |  | ✓ | ✓ | ✓ |  |
| R23 | 定期更新 |  |  |  |  |  |  |  |
| R24 | 用量与成本 |  |  |  |  |  |  | ✓ |

| 编码 | 功能 | GPT Researcher | STORM | Open DR | DeerFlow | Local DR | Open Notebook | SurfSense | PaperQA2 | Vane | **Loom** |
|---|---|---|---|---|---|---|---|---|---|---|---|
| R01 | 开始前追问 |  |  | ✓ | ✓ |  |  |  |  |  |  |
| R02 | 可修改的调研计划 | 部分 |  | 部分 | 部分 |  |  |  |  |  | ✓ |
| R03 | 实时进度与步骤 | ✓ | ✓ |  |  | ✓ |  |  |  | ✓ | ✓ |
| R04 | 运行中调整或中断 |  | ✓ |  |  | ✓ |  |  |  |  | 部分 |
| R05 | 后台运行与完成通知 |  |  |  | ✓ | ✓ |  |  |  |  | ✓ |
| R06 | 并行子 Agent | ✓ | ✓ | ✓ | ✓ |  |  |  |  |  |  |
| R07 | 本地文件、项目资料 | ✓ |  |  |  | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| R08 | 限定网站或来源类型 | ✓ |  |  |  | ✓ | ✓ |  | ✓ | ✓ | ✓ |
| R09 | 连接器、MCP | ✓ |  | ✓ | ✓ | 部分 |  | ✓ |  |  |  |
| R10 | 来源评估 | 部分 |  |  |  | ✓ |  |  | ✓ |  | 部分 |
| R11 | 行内引用 | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| R12 | 引用原文摘录 |  |  |  |  |  | 部分 | ✓ | ✓ |  | ✓ |
| R13 | 目录导航 | ✓ | ✓ |  |  | ✓ |  |  |  |  | ✓ |
| R14 | 来源列表 | ✓ |  |  |  | ✓ |  |  |  | ✓ | ✓ |
| R15 | 对照表、数据表 |  |  |  |  |  | 部分 |  |  |  | ✓ |
| R16 | 思维导图 |  | ✓ |  |  |  |  | ✓ |  |  |  |
| R17 | 其他形式 | 部分 |  |  | ✓ |  | ✓ | ✓ |  |  |  |
| R18 | 报告追问 | ✓ |  |  | ✓ | ✓ | ✓ | ✓ |  | ✓ | ✓ |
| R19 | 编辑、改写报告 |  |  |  |  |  |  | ✓ |  | 部分 |  |
| R20 | 资料库与复用 |  | 部分 |  |  | ✓ | ✓ | ✓ |  | 部分 | ✓ |
| R21 | 导出 | ✓ |  |  |  | ✓ |  | ✓ |  | ✓ | ✓ |
| R22 | 分享 |  |  |  | ✓ |  |  |  |  |  |  |
| R23 | 定期更新 |  |  |  | ✓ | ✓ |  |  |  |  |  |
| R24 | 用量与成本 | ✓ |  |  | ✓ | ✓ |  |  | ✓ |  | ✓ |

## 3. 值得看的做法

- **计划可以改，但要有默认值。** ChatGPT 与 Gemini 都先给计划，用户确认才开始。Perplexity 不让改，换来几分钟出结果。Loom 把它做成可选步骤。
- **运行中的指令要有回执。** Local Deep Research 对每条指令回复“已采用”或“未采用”，用户不必猜它有没有听见。
- **表格的每一格都要能查。** Elicit 每列是“名称加提取说明”，点一格就看到支持它的原文。Gemini Notebook 用一句话描述行和列即可生成表。
- **来源要能逐个决定用多少。** Open Notebook 让每个来源选择不用、只用摘要或用全文，并显示预计 token。
- **成品有版本。** SurfSense 对报告下修改指令，每次生成一个版本，可来回切换。

## 4. Loom 的落点

| 做法 | Loom 中的实现 |
|---|---|
| 先列计划（R02） | 新研究可选“先列计划”。计划回来后可直接开始，也可先回复修改 |
| 限定来源（R08） | 选择全部、只看项目或只看网页，可填写网站 |
| 目录与来源（R13、R14） | 报告旁显示目录；引用区同时列出文件与网页 |
| 对照数据（R15、R20） | 选择“产品对比”后，报告附一份资料库：产品、标签、功能、每个产品的做法与出处 |
| 导出（R21） | 报告存为 Markdown，资料库存为 JSON |

## 5. 资料库格式

每个主题一个 `*.library.json`，放在项目的 `docs/` 或 `research/` 下，Loom 会自动列出。Research 回答末尾的 `loom-library` 代码块用同一格式。

| 字段 | 内容 |
|---|---|
| `format` | 固定为 `loom-library/1` |
| `title`、`summary`、`updated`、`report` | 主题、一句话说明、日期、报告的相对路径 |
| `groups[]` | 功能分组：`id`、`title` |
| `features[]` | `id`、`title`、`group`，可选 `summary` |
| `products[]` | `id`、`name`、`tags`、`summary`，可选 `url`、`stars`、`note`（笔记的相对路径）、`self`（本产品） |
| `products[].features` | 以功能 `id` 为键：`status`（`yes`、`partial`、`no`、`unknown`）、`how`（做法）、`sources`（出处网址） |

未写入的格子等同 `unknown`。用 `loom library check 文件` 校验，用 `loom library show 主题 --feature 编码` 查看某个功能在各产品中的做法。

ADE、Harness 与个人 Agent 三份资料库由 2026-12-14 的功能报告和各产品笔记转换而来。笔记没有写明做法的格子只有状态，部分格子引用该产品的“底层”说明。
