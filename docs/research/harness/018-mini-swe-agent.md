# mini-swe-agent

[SWE-agent/mini-swe-agent](https://github.com/SWE-agent/mini-swe-agent) @ [`04d809c`](https://github.com/SWE-agent/mini-swe-agent/tree/04d809ceab9df28f9adaed044884180159172930)（2026-12-10）· 10.5k ★ · Python · MIT

> 读取 README 与文档。当前为 v2。

## 定位

SWE-bench 团队（Princeton、Stanford）的「极简 harness」：Agent 类约 100 行 Python，只给模型一个 bash，SWE-bench Verified 得分超过 74%。被多家公司和高校用作评测基线。[README.md](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/README.md)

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
