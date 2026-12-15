# ZeroClaw

[zeroclaw-labs/zeroclaw](https://github.com/zeroclaw-labs/zeroclaw) @ [`669cf07`](https://github.com/zeroclaw-labs/zeroclaw/tree/669cf079548e309a10c652f8ba91b4459e2a5414)（2026-12-10）· 33.7k ★ · Rust · MIT 或 Apache-2.0

> **初查记录（2026-12-10）**　只读了 README；`docs/book/` 只看了目录。

## 定位

「你拥有 Agent、数据和运行它的机器」。一个单一 Rust 二进制的 Agent runtime：约 20 家模型 provider，30 多个渠道（Discord、Telegram、Matrix、邮件、语音、webhook、CLI），工具、沙箱和硬件外设。官网有与 Hermes Agent、OpenClaw 的对比页。[README.md](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/README.md)

## 功能全景与技术架构

**渠道 → Agent 别名与配置档 → 工具及记忆 → SOP 或普通对话**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 配置组合 | 模型提供方、风险配置、运行配置和技能包可用别名复用。运行配置管理迭代限制等行为，风险配置单独规定自主程度和隔离策略。 | [introduction](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/docs/book/src/introduction.md) · [concept-runtime-profile](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/docs/book/src/_snippets/concept-runtime-profile.md) · [concept-risk-profile](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/docs/book/src/_snippets/concept-risk-profile.md) |
| 多角色 | 每个 Agent 关联自己的工作区、记忆和配置引用。临时子任务继承父身份和安全策略，独立 Agent 间通信需通过共同的 peer group。 | [concept-multi-agent](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/docs/book/src/_snippets/concept-multi-agent.md) |
| 技能与渠道 | 一个技能包可以挂到多个 Agent 或渠道。把共享能力与个人记忆分开，避免复用技能时把用户的历史数据也带到另一身份。 | [concept-skill-bundle](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/docs/book/src/_snippets/concept-skill-bundle.md) · [concept-multi-agent](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/docs/book/src/_snippets/concept-multi-agent.md) |
| 明确流程 | SOP 用触发、步骤、人工关口和执行记录描述可以审计的过程。Webhook、MQTT、文件系统、AMQP 与定时事件有实际入口；外设和日历触发在指南中仍标为未接实时源。 | [sop](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/docs/book/src/sop/index.md) |
| 异常与运维 | 等待授权超时可以升级或取消。配置的自动通过路径需单独核查。升级记录和运行状态需要可靠落地，不能仅由一次提醒发送成功推导任务已经推进。 | [sop](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/docs/book/src/sop/index.md) |

### 运行路径与状态归属

Rust 模块区分渠道、模型运行循环、记忆后端和定时调度。SopEngine 独立维护确定性的流程状态，网关提供查询和批准入口。普通模型对话可以调用工具，固定 SOP 则有明确的前后步骤和审核历史。

**源码入口**　[运行循环](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/crates/zeroclaw-runtime/src/agent/loop_.rs) · [SOP执行](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/crates/zeroclaw-runtime/src/sop/engine.rs) · [SOP接口](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/crates/zeroclaw-gateway/src/api_sop.rs) · [渠道注册](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/src/channels/mod.rs) · [SQLite记忆](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/crates/zeroclaw-memory/src/sqlite.rs) · [定时任务](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/crates/zeroclaw-runtime/src/cron/scheduler.rs)

## 无人答复时流程怎样继续

SOP 跑到人工关口后可能长时间无人答复。默认升级策略让它继续等待，刷新等待时间，再按配置向另一条路线提示。也可配置超时取消，代码另有自动批准分支。

升级和取消都要求先把关口事件可靠记录下来。写入失败时跳过本次变更，等待下一次检查。升级通知投递成败与审批是否放行相互独立。

**Loom 验收建议**　让审计存储暂时不可写，再模拟提醒投递失败。界面分别显示仍在等待和提醒失败，不能因为定时器到期就把任务标成已获批准。

文档与实现　[README.md](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/README.md) · [timeout.rs L10](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/crates/zeroclaw-runtime/src/sop/approval/timeout.rs#L10) · [broker.rs](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/crates/zeroclaw-runtime/src/sop/approval/broker.rs)

[检索该产品的文档](../sources.html#p08) · [官方入口](https://docs.zeroclaw.com/master/en) · [官网原始索引](https://docs.zeroclaw.com/master/en/llms.txt) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | CLI（`zeroclaw agent`）、Web dashboard |
| U2 常驻进程 | 单二进制；HTTP / WebSocket gateway |
| U3 Agent loop | 自研；crate 划分为 channels、providers、tools、hardware 等 |
| U4 模型 | 可插拔 provider；fallback 链与路由；可导入 `~/.codex/auth.json` 使用 Codex 订阅，Claude Max 用 `claude setup-token` |
| U6 控制面协议 | HTTP / WS；ACP（JSON-RPC 2.0 over stdio） |
| U7 配置 | 单个 TOML `~/.zeroclaw/config.toml`，带 `schema_version`，配置参考由 schema 生成 |
| U8 执行隔离 | 工作区边界、命令策略；OS 沙箱 Landlock / Bubblewrap / Seatbelt / Docker |

## 基础功能

B1–B8 均有对应能力。B5 可把技能包绑定到 Agent 或渠道，见[技能接口](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/crates/zeroclaw-gateway/src/api_skills.rs)。默认自治级别为 `supervised`：中风险操作要审批，高风险操作直接阻止；开发机可开 YOLO 模式。

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| A11 | SOP 引擎 | MQTT、webhook、文件系统、AMQP 和 cron 可触发。[外设和日历事件](https://github.com/zeroclaw-labs/zeroclaw/blob/669cf079548e309a10c652f8ba91b4459e2a5414/crates/zeroclaw-runtime/src/sop/types.rs#L168) 已定义，尚无实时驱动 | 参考 |
| A18 | OS 沙箱 | macOS 用 Seatbelt | 参考 |
| A21 | Tool receipts | 给工具执行生成加密回执 | 参考（审计） |
| A27 | 硬件外设 | 通过 `Peripheral` trait 支持树莓派、STM32、Arduino、ESP32 的 GPIO / I2C / SPI / USB | 不适用 |
| A30 | ACP | 编辑器集成 | — |
| A32 | dashboard | 聊天、记忆浏览、配置编辑、cron 管理、工具检查 | 参考 |
| A35 | 复用 Codex / Claude 订阅 | 见上 | 已有（Loom 直接驱动 CLI） |

## 值得参考的实现

- **风险分级的默认自治档**：按操作风险分「直接执行 / 需审批 / 禁止」，而不是按工具类型。可作为 Loom 三档权限的补充说明。
- **配置带 schema 版本**：配置文件写 `schema_version`，参考文档由 schema 生成。Loom 若增加用户可编辑的配置文件，可沿用这一做法。

## 不宜照搬

- 渠道、provider、硬件全部塞进一个二进制，功能面太宽；Loom 不需要硬件和 IM 这层。
