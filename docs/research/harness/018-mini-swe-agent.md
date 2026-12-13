# mini-swe-agent

[SWE-agent/mini-swe-agent](https://github.com/SWE-agent/mini-swe-agent) @ [`04d809c`](https://github.com/SWE-agent/mini-swe-agent/tree/04d809ceab9df28f9adaed044884180159172930)（2026-12-10）· 10.5k ★ · Python · MIT

> **初查记录（2026-12-10）**　读取 README 与文档。当前为 v2。

## 定位

SWE-bench 团队（Princeton、Stanford）的「极简 harness」：Agent 类约 100 行 Python，只给模型一个 bash，SWE-bench Verified 得分超过 74%。被多家公司和高校用作评测基线。[README.md](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/README.md)

## 最小循环在哪里停下来

每一步先把历史交给模型，再把返回动作依次交给环境，最后将观察结果重新格式化为消息。模型、执行环境和历史序列化因而可以分别替换。

默认实现在下次模型请求前检查步数、累计费用和墙钟时间。费用从上一条模型返回的元数据累加。达到限制与超时使用不同退出状态，因此费用阈值可能在最后一次调用后被越过。

**Loom 验收建议**　预算界面标明检查时点和用量是否缺失。区分达到预算、单次工具还在运行、模型正常交卷，避免把停止继续请求误报成已取消在途动作。

文档与实现　[default.md](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/docs/reference/agents/default.md) · [default.py L126](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/src/minisweagent/agents/default.py#L126) · [default.py L159](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/src/minisweagent/agents/default.py#L159)

[检索该产品的文档](../sources.html#h18) · [官方入口](https://mini-swe-agent.com/latest) · [官网原始索引](https://mini-swe-agent.com/latest/sitemap.xml) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | Python；pip / uv |
| HU2 核心架构 | 单循环：模型输出命令 → 在环境里执行 → 结果追加进线性历史 |
| HU3 模型层 | LiteLLM、OpenRouter、Portkey；`/completion` 与 `/response` 接口 |
| HU4 工具执行与隔离 | 环境可换：本机、Docker / Podman、Singularity / Apptainer、bubblewrap、contree |
| HU5 会话存储 | 轨迹文件（消息列表） |
| HU6 前端形态 | `mini` 交互 CLI |
| HU7 对外接入 | Python 库；批量评测脚本 |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1 | 文件读写与编辑 | 部分 | 只经 bash |
| HB2 | Shell 执行 | ✓ | 唯一的工具 |
| HB3 | 代码检索 | 部分 | 经 bash |
| HB4 | 权限与审批档位 | 部分 | 交互模式可逐条确认 |
| HB5–HB6 | 会话、压缩 | ✗ | 线性历史 |
| HB7 | 多模型 | ✓ | — |
| HB8 | 项目指令文件 | ✗ | — |
| HB9 | 非交互模式 | ✓ | 批量运行 |
| HB10 | MCP 客户端 | ✗ | — |

附加功能基本没有，这是设计目标。

## 值得参考的实现

- **作为复杂度参照**：评估一个 harness 功能的价值时，先问「只有 bash + 线性历史的 mini 能否做到」。
- **执行环境与 Agent 分离**：同一个 Agent 可以换不同环境运行，适合评测与隔离。

## 不宜照搬

- 没有审批与沙箱以外的安全控制，不适合直接交给用户日常使用。
