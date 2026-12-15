# OpenJarvis

[open-jarvis/OpenJarvis](https://github.com/open-jarvis/OpenJarvis) @ [`a5d7e75`](https://github.com/open-jarvis/OpenJarvis/tree/a5d7e75c56eef882298f54b265cb41f2fe0561cf)（2026-12-10）· 21.2k ★ · Python（含 Rust 扩展）· Apache-2.0

> **初查记录（2026-12-10）**　只读了 README，并按关键词统计了文件树。

## 定位

斯坦福 Hazy Research 的「个人设备上的个人 AI」，属于 Intelligence Per Watt 研究计划。观点是：多数「个人」Agent 仍把智能交给云 API，所以要做本地优先的技术栈，并把能耗、FLOPs、延迟、成本作为一等评估指标。安装时一并装好 Ollama 和入门模型。[README.md](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/README.md)

## 功能全景与技术架构

**CLI 或 SDK → 路由与 Agent → 推理引擎、记忆和工具 → 轨迹反馈**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 模型与执行 | Intelligence 描述模型身份和量化等属性，Engine 负责实际推理。部署时先判断机器有哪些可用引擎，再选择能加载的模型。 | [engine](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/docs/architecture/engine.md) · [intelligence](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/docs/architecture/intelligence.md) |
| 任务链路 | 输入经过配置和发现、模型路由、Agent 执行、按需检索或使用工具，最后形成回复并写入轨迹。交互入口和兼容 API 可复用同一能力。 | [query-flow](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/docs/architecture/query-flow.md) |
| 资料 | 文档分块后写入存储，支持 SQLite 全文检索及其他向量或混合后端。组合检索可以融合不同排序，而不必把所有结果的原始分数视为同一单位。 | [memory](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/docs/user-guide/memory.md) |
| 技能与隐私 | 技能组织多步工具和决策方法。安全模块会检查输入和输出中的敏感内容，保留轨迹用于学习时还要明确哪些字段适合记录。 | [skills](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/docs/user-guide/skills.md) · [security](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/docs/user-guide/security.md) |
| 评估与学习 | 采集耗时、结果和反馈后按查询类别学习路由。只有达到样本要求且目标模型仍可用时才采用历史偏好，冷启动需要默认模型。 | [learning](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/docs/architecture/learning.md) |

### 运行路径与状态归属

Python 路由和编排器连接服务入口、模型和记忆。Rust 侧另有轨迹采集和分析组件。一次请求的实时执行与后续基于轨迹更新策略是两段工作，可单独评估换模型和换检索方案的效果。

**源码入口**　[路由策略](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/src/openjarvis/learning/routing/learned_router.py) · [编排器](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/src/openjarvis/agents/orchestrator.py) · [API入口](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/src/openjarvis/server/routes.py) · [记忆存储](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/src/openjarvis/memory/store.py) · [轨迹分析](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/rust/crates/openjarvis-traces/src/analyzer.rs) · [轨迹采集](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/rust/crates/openjarvis-traces/src/collector.rs)

## 按历史表现自动选择模型

同一用户的短问答和复杂分析未必适合同一模型。学习型路由按问题类别保存候选模型，样本不足或首选模型离线时可使用默认、备用或其余可用模型。

刷新策略时从轨迹库取历史，按问题分类与模型分组，累计调用数、耗时、成功数和用户反馈。选择时还会核对可用列表。没有轨迹时会报告未更新。

**Loom 验收建议**　模型选择器给出这一次实际选择和回退原因。用历史首选下线、样本太少和所有模型不可用验证界面，手动指定的模型应保留原选择。

文档与实现　[README.md](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/examples/multi_model_router/README.md) · [learned_router.py L53](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/src/openjarvis/learning/routing/learned_router.py#L53) · [learned_router.py L73](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/src/openjarvis/learning/routing/learned_router.py#L73)

[检索该产品的文档](../sources.html#p11) · [官方入口](https://open-jarvis.github.io/OpenJarvis) · [官网原始索引](https://open-jarvis.github.io/OpenJarvis/sitemap.xml) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | `jarvis` CLI；`jarvis gui` 启动本机 API 服务与浏览器界面；桌面安装包（dmg、exe、deb 等） |
| U3 Agent loop | 八个内置 Agent，分按需、定时、持续三种执行方式：`morning_digest`、`deep_research`、`monitor_operative`、`orchestrator`、`native_react`、`operative`、`native_openhands`（CodeAct）、`simple` |
| U4 模型 | 本地 Ollama 为主，也可用云端引擎 |

## 功能

| 编码 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|
| B2 | ✓ | [渠道默认关闭](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/docs/user-guide/channels.md)，配置后由不同适配器直接连接平台，如 [Telegram](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/src/openjarvis/channels/telegram.py) | — |
| B8 | 部分 | [能力策略](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/src/openjarvis/security/capabilities.py)定义工具访问授权，交互审批范围未核 | — |
| B5 | ✓ | 技能即工具，Agent 从目录中发现并调用；遵循 agentskills.io | — |
| B6 | ✓ | `scheduled-monitor` 预设：带记忆的定时 Agent | 参考 |
| A08、A09 | ✓ / 部分 | `jarvis skill install hermes:arxiv`：可导入 Hermes（约 150 个）和 OpenClaw（约 1.37 万个）技能 | 不适用 |
| A10 | ✓ | 持续运行的 operative Agent | 不适用 |
| A25 | ✓ | 晨间简报生成语音 | 不适用 |
| A31 | ✓ | `jarvis connect gdrive`：一次 OAuth 覆盖 Gmail、日历、任务 | 不适用 |
| A33 | ✓ | 能耗与成本是一等指标 | 参考 |
| — | 预设 | `jarvis init --preset morning-digest-mac` 等，一条命令得到完整配置 | 参考 |
| — | `jarvis doctor` | 后台下载大模型时查看状态 | 已有类似（`loom agent doctor`） |

## 对 Loom

可借鉴「预设」：把常见用法打包成一条命令的初始配置。Loom 的 Research 可以提供「架构梳理」「依赖审计」等预设问题模板。

## 不宜照搬

- 研究项目属性较强，产品体验和多渠道都不是重点。
