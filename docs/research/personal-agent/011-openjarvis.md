# OpenJarvis

[open-jarvis/OpenJarvis](https://github.com/open-jarvis/OpenJarvis) @ [`a5d7e75`](https://github.com/open-jarvis/OpenJarvis/tree/a5d7e75c56eef882298f54b265cb41f2fe0561cf)（2026-12-10）· 21.2k ★ · Python（含 Rust 扩展）· Apache-2.0

> 只读了 README，并按关键词统计了文件树。

## 定位

斯坦福 Hazy Research 的「个人设备上的个人 AI」，属于 Intelligence Per Watt 研究计划。观点是：多数「个人」Agent 仍把智能交给云 API，所以要做本地优先的技术栈，并把能耗、FLOPs、延迟、成本作为一等评估指标。安装时一并装好 Ollama 和入门模型。[README.md](https://github.com/open-jarvis/OpenJarvis/blob/a5d7e75c56eef882298f54b265cb41f2fe0561cf/README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | `jarvis` CLI；`jarvis gui` 启动本机 API 服务与浏览器界面；桌面安装包（dmg、exe、deb 等） |
| U3 Agent loop | 八个内置 Agent，分按需、定时、持续三种执行方式：`morning_digest`、`deep_research`、`monitor_operative`、`orchestrator`、`native_react`、`operative`、`native_openhands`（CodeAct）、`simple` |
| U4 模型 | 本地 Ollama 为主，也可用云端引擎 |

## 功能

| 编码 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|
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
