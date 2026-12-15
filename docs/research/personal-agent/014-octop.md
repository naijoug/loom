# Octop

[TencentCloud/Octop](https://github.com/TencentCloud/Octop) @ [`5a8fbf8`](https://github.com/TencentCloud/Octop/tree/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea)（2026-12-10）· 13.2k ★ · Python · MIT

> **初查记录（2026-12-10）**　只读了 README。

## 定位

腾讯云的自托管 AI 助手，面向家庭和小团队：一个管理员、多个成员，每个成员可以用不同的「专家」（Agent）。一个 `octop run` 进程同时提供 Web 控制台、CLI、IM 渠道和 cron。[README.md](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/README.md)

## 功能全景与技术架构

**多用户入口 → Gateway 路由 → 专家与团队 → 检查点和回信**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 个人与家庭 | Dashboard 和聊天平台连接到同一实例，多个用户可使用不同专家。模型、工作区、渠道和记忆属于需要单独配置的资源。 | [architecture](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/docs/architecture.md) |
| 同步求助 | 主 Agent 可在当前任务中同步询问另一 Agent，拿到一次性结果再继续；后台方式则立即得到 `job_id`，主会话可以继续交互。 | [agent-delegation](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/docs/agent-delegation.md) |
| 异步协作 | 收件箱 worker 执行目标任务，把结果带回来源线程。Dashboard 的回复已在检查点中，只需增加未读提示；IM 则通过 Gateway 主动推送。 | [agent-interop-mailbox](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/docs/agent-interop-mailbox.md) · [agent-delegation](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/docs/agent-delegation.md) |
| 专家团队 | 主持人有独立工作区和记忆，负责调度和总结。成员仍能单聊或加入其他团队。连接器目录提供 OAuth 或 MCP 接入，ACP 还支持双向协作。 | [expert-teams](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/docs/expert-teams.md) · [connectors](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/docs/connectors.md) · [acp](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/docs/acp.md) |
| 常驻与扩容 | 主动关怀避开用户正在操作的时间段，Cron 处理明确日程。单机可用 SQLite，多实例部署指南描述共享 PostgreSQL 和浏览器会话保持。 | [cluster_CN](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/docs/cluster_CN.md) · [architecture](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/docs/architecture.md) |

### 运行路径与状态归属

Python 应用把 LangGraph 运行时、IM 网关和 React 控制台组合起来。处理器负责入站与回信，团队队列负责异步互调，记忆 API 独立提供查询。主动调度的目标选择与消息真正投递由不同模块完成。

**源码入口**　[主动调度](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/src/octop/infra/proactive/scheduler.py) · [网关处理](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/src/octop/infra/gateway/process/processor.py) · [记忆API](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/src/octop/api/routers/memory.py) · [IM桥接](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/src/octop/infra/gateway/channels/telegram_bridge.py) · [定时管理](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/src/octop/infra/cron/manager.py)

## 主动提醒怎样避免打断用户

主动关怀在最短和最长间隔内抽取时间，再检查是否落入允许打扰的窗口。窗口可以跨午夜。错过时间时等下一次开放，用户正在交互或安静时间不足时也会推迟。

调度模块分开处理目标会话选择和间隔退避。自己发出的提醒不计作用户回访，避免在用户没有回应时反复把活跃度重置。

**Loom 验收建议**　测试夜间跨日、用户在发送前重新上线以及长时间未回复三种情况。界面应能解释为什么推迟，并允许为单个项目静音。

文档与实现　[README.md](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/README.md) · [scheduler.py L1](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/src/octop/infra/proactive/scheduler.py#L1) · [scheduler.py L76](https://github.com/TencentCloud/Octop/blob/5a8fbf816b65ee74d6b4c3b62f3ada487fd334ea/src/octop/infra/proactive/scheduler.py#L76)

[检索该产品的文档](../sources.html#p14) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | Web 控制台（React + Ant Design）、Windows / macOS / Linux 桌面端、飞牛 NAS 包、CLI |
| U2 常驻进程 | 单进程 FastAPI；不用外部队列，Web、IM、cron 都经同一个进程内 `HarnessProcessor`；全部状态可从控制面数据库重建，重启安全 |
| U3 Agent loop | Octop Harness（独立仓库）：模型路由、工具、技能、对话检查点 |
| U5 渠道 | Octop Gateway：飞书、钉钉、QQ、微信、Telegram、Discord、Slack、WhatsApp、企业微信 |
| U6 控制面协议 | HTTP / SSE / WebSocket API；ACP |
| U7 存储与记忆 | 控制面 SQLite（WAL）或 PostgreSQL；Agent 文件可放本地、Docker 沙箱、PostgreSQL、COS / S3；Octop Memory 分层召回，记忆随工作区迁移 |

## 功能

| 编码 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|
| B8 | ✓ | JWT 多用户隔离、工具审批、shell 护栏、PII 脱敏 | — |
| A01 | 部分 | 16 种 MBTI 人格模板和测试 | 不适用 |
| A05 | ✓ | 文档 RAG，部署内可共享 | 不适用 |
| A16 | ✓ | AgentTeams（Beta）：协调者调度多个专家 | 不适用 |
| A17、A30 | ✓ | **ACP 双向**：入站 `octop acp --agent main` 让 Zed、OpenCode 使用 Octop；出站把任务委派给 OpenCode、CodeBuddy、Claude Code、Codex，带权限门 | 参考 |
| A26 | ✓ | Browser AI+（无头 Chromium）、远程桌面 | 不适用 |
| A31 | ✓ | 腾讯文档、会议等连接器；OAuth 与 MCP 网关 | 不适用 |
| A34 | ✓ | 多用户 | 不适用 |
| A36 | 部分 | 与另一个 Octop 实例互联，浏览和使用对方的专家，历史留在对方 | 不适用 |
| — | Terminal AI+ | 浏览器中的交互 shell，AI 辅助执行命令和排错 | 参考 |

## 值得参考的实现

- **单进程、状态可重建**：所有入口经同一个处理器，重启后从数据库恢复。与 Loom「loomd 重启后从 SQLite 恢复、标记中断」的设计一致，可作为旁证。
- **ACP 双向**：Loom 目前只作 ACP 客户端。如果以后要让编辑器使用 Loom 的会话，可以参考 `octop acp` 的入站模式。

## 不宜照搬

- 远程桌面、多用户、跨实例协作超出 Loom 的本机单用户范围。
