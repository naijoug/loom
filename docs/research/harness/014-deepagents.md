# Deep Agents

[langchain-ai/deepagents](https://github.com/langchain-ai/deepagents) @ [`985f0e0`](https://github.com/langchain-ai/deepagents/tree/985f0e0c9a267a5d7de584c08c2ec498aafedde4)（2026-12-10）· 31.9k ★ · Python（另有 deepagents.js）· MIT

> **初查记录（2026-12-10）**　读取 README 与 `libs/` 下各包的 README。

## 定位

LangChain 的「开箱即用的 agent harness」：一个有主见、可替换任意部件的 Agent。底层是 LangGraph（流式、持久化、检查点），配 LangSmith 追踪与评估。另有现成的终端编码 Agent **Deep Agents Code（`dcode`）**。[README.md](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/README.md)

## 功能全景与技术架构

**应用或 dcode → LangGraph 执行图 → 中间件 → 可替换后端和子任务**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 组装 Agent | 开发者选择模型、工具、系统说明和持久化方式，工厂构建可流式执行的图。CLI 封装常见开发配置，库用户可以替换中间件。 | [项目说明](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/README.md) · [deepagents](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/deepagents/README.md) |
| 文件工作 | 将临时状态、真实目录、持久存储或远端沙箱挂到不同路径。组合后端按最长前缀路由，搜索结果要返回完整逻辑路径，否则下一步可能读取错误位置。 | [backends](https://docs.langchain.com/oss/python/deepagents/backends) · [sandboxes](https://docs.langchain.com/oss/python/deepagents/sandboxes) |
| 知识管理 | 常驻记忆提供连续指令，技能以元数据先行、需要时加载正文。两者都可以来自文件后端，生命周期由后端和应用配置决定。 | [memory](https://docs.langchain.com/oss/python/deepagents/memory) · [skills](https://docs.langchain.com/oss/python/deepagents/skills) |
| 委派 | 主 Agent 把独立调查交给具备所需工具的子 Agent，收到结论后继续。子任务的上下文与底层文件是否共享应分别配置，避免多个执行者误改同一路径。 | [subagents](https://docs.langchain.com/oss/python/deepagents/subagents) |
| 交互与隔离 | 人类介入可以通过图中断和恢复承接。沙箱后端把代码运行放到隔离环境。ACP 入口服务于编辑器，部署时仍要另配模型、工具和凭据。 | [sandboxes](https://docs.langchain.com/oss/python/deepagents/sandboxes) · [acp](https://docs.langchain.com/oss/python/deepagents/acp) |

### 运行路径与状态归属

`graph.py` 负责装配，文件、技能、记忆与子 Agent 中间件分别扩展模型可见能力。Backend 决定数据实际位置，图检查点记录执行状态。保存检查点不能自动回滚外部服务已经完成的写入。

**源码入口**　[执行图](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/deepagents/deepagents/graph.py) · [文件中间件](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/deepagents/deepagents/middleware/filesystem.py) · [子任务](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/deepagents/deepagents/middleware/subagents.py) · [后端路由](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/deepagents/deepagents/backends/composite.py) · [技能加载](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/deepagents/deepagents/middleware/skills.py) · [记忆注入](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/deepagents/deepagents/middleware/memory.py)

## 同一个文件工具如何访问多种存储

Agent 使用相同的文件工具访问工作目录和持久记忆。开发者可以把特定路径交给单独的存储实现，其余请求交给默认后端。界面上相邻的目录可能具有不同生命周期。

`CompositeBackend` 优先匹配最长路径前缀，转发前剥掉路由部分。搜索匹配和 glob 还要重写查询或把前缀补回结果，保证模型随后能用返回的路径重新读取。

**Loom 验收建议**　把会话附件和项目文件放入不同存储，用同名文件及嵌套前缀验证列举、搜索、读取的一致性。删除会话前应明确哪些内容会一起消失。

文档与实现　[README.md](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/deepagents/README.md) · [composite.py L231](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/deepagents/deepagents/backends/composite.py#L231) · [filesystem.py](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/deepagents/deepagents/middleware/filesystem.py)

[检索该产品的文档](../sources.html#h14) · [官方入口](https://docs.langchain.com/oss/python/deepagents) · [官网原始索引](https://docs.langchain.com/sitemap.xml) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | Python 包；`dcode` 安装脚本 |
| HU2 核心架构 | `create_deep_agent` + middleware；monorepo：`deepagents`（SDK）、`code`（dcode）、`acp`、`evals`、`talon`、`partners` |
| HU3 模型层 | 任意支持工具调用的模型 |
| HU4 工具执行与隔离 | 可插拔文件系统后端：本机、沙箱、远程；沙箱伙伴 Daytona、Modal、Runloop、Vercel、QuickJS |
| HU5 会话存储 | LangGraph 状态与 store 后端 |
| HU6 前端形态 | dcode 的 Textual TUI |
| HU7 对外接入 | 库；ACP 连接器（可把 dcode 作为 ACP 服务给 Zed 用） |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1–HB3 | 文件、Shell、检索 | ✓ | 文件系统工具 + shell |
| HB4 | 权限与审批档位 | ✓ | human-in-the-loop：执行前批准、修改或拒绝工具调用 |
| HB5 | 会话续接与历史 | ✓ | LangGraph 持久化 |
| HB6 | 上下文压缩 | ✓ | 摘要长线程，把工具输出转存到磁盘 |
| HB7 | 多模型 | ✓ | — |
| HB8 | 项目指令文件 | ？ | — |
| HB9 | 非交互模式 | ✓ | 库调用 |
| HB10 | MCP 客户端 | ✓ | — |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA01 | 子 Agent | 隔离上下文窗口 | — |
| HA14 | 持久记忆 | 可插拔 store | 不适用 |
| HA17 | 技能 | 按需加载 | — |
| HA16、HA20 | dcode hooks、扩展 | `libs/code/HOOKS.md`、`EXTENSIONS.md` | — |
| HA38 | 价格 | `libs/code/PRICING.md` | — |
| HA27 | ACP | `libs/acp` | 可经通用 ACP 接入 |
| HA35、HA36 | Talon（实验） | 本机常驻运行时：渠道适配器、cron 调度；README 声明尚无生产级 HITL 与多租户边界 | 不适用 |
| HA39 | 追踪与评估 | LangSmith；`evals` 接 Harbor | — |

## 值得参考的实现

- **威胁模型写得很细**：`libs/code/THREAT_MODEL.md` 约 118 KB，逐项列出攻击面与缓解。Loom 做权限与沙箱设计时可以参照它的结构。[THREAT_MODEL.md](https://github.com/langchain-ai/deepagents/blob/985f0e0c9a267a5d7de584c08c2ec498aafedde4/libs/code/THREAT_MODEL.md)
- **工具输出落盘**：大输出写文件、上下文里只留引用。

## 不宜照搬

- 绑定 LangGraph / LangSmith 生态；Loom 只需要把 dcode 当作 ACP Agent 接入。
