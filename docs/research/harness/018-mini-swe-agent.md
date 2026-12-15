# mini-swe-agent

[SWE-agent/mini-swe-agent](https://github.com/SWE-agent/mini-swe-agent) @ [`04d809c`](https://github.com/SWE-agent/mini-swe-agent/tree/04d809ceab9df28f9adaed044884180159172930)（2026-12-10）· 10.5k ★ · Python · MIT

> **初查记录（2026-12-10）**　读取 README 与文档。当前为 v2。

## 定位

SWE-bench 团队（Princeton、Stanford）的「极简 harness」：Agent 类约 100 行 Python，只给模型一个 bash，SWE-bench Verified 得分超过 74%。被多家公司和高校用作评测基线。[README.md](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/README.md)

## 功能全景与技术架构

**任务与 YAML 配置 → 模型查询 → 环境执行 → 观察与轨迹**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 构造任务 | 在 CLI 或 Python 中选择模型、环境和 Agent 配置。YAML 模板定义系统说明、任务文本、观察格式和限制，适合固定条件后重跑同一任务。 | [control_flow](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/docs/advanced/control_flow.md) · [yaml_configuration](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/docs/advanced/yaml_configuration.md) |
| 循环 | 每一步将当前消息交给模型，抽取动作，交给环境执行并把观察写回消息。格式不合要求、超预算和正常提交通过不同状态结束或恢复。 | [control_flow](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/docs/advanced/control_flow.md) |
| 运行环境 | 本机环境直接访问工作目录，容器环境可以指定镜像并隔离任务。命令的执行目录与进程状态由所选环境决定，不能假定连续动作共用交互式 shell。 | [environments](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/docs/advanced/environments.md) |
| 评测 | SWE-bench 入口按实例选择环境和任务，记录提交内容与退出结果。比较模型时应同时保留镜像、模型参数、步数与预算，避免归因到错误变量。 | [swebench](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/docs/usage/swebench.md) · [yaml_configuration](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/docs/advanced/yaml_configuration.md) |
| 复盘 | 输出文件保存交互、结果及元数据，Inspector 可回看模型决策和命令反馈。轨迹重放用于观察，不等于恢复仍在运行的旧容器。 | [inspector](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/docs/usage/inspector.md) · [output_files](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/docs/usage/output_files.md) |

### 运行路径与状态归属

DefaultAgent 编排 query 和 execute_actions，模型包装负责调用与观察格式，Environment 负责操作系统边界。任务入口与评测入口复用循环并分别管理输出，是研究最小可替换执行链的参照。

**源码入口**　[执行循环](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/src/minisweagent/agents/default.py) · [模型适配](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/src/minisweagent/models/litellm_model.py) · [Docker环境](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/src/minisweagent/environments/docker.py) · [本机环境](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/src/minisweagent/environments/local.py) · [命令行](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/src/minisweagent/run/mini.py) · [评测入口](https://github.com/SWE-agent/mini-swe-agent/blob/04d809ceab9df28f9adaed044884180159172930/src/minisweagent/run/benchmarks/swebench.py)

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
