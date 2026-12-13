# nanobot

[HKUDS/nanobot](https://github.com/HKUDS/nanobot) @ [`d595697`](https://github.com/HKUDS/nanobot/tree/d595697ff98eb1b6cd1c6597fc46b7f27630833f)（2026-12-10）· 50.7k ★ · Python · MIT

> **初查记录（2026-12-10）**　读了 README、`docs/memory.md`、`docs/architecture.md`；其余只看了文件树。

## 定位

港大 HKUDS 的「轻量开源个人 Agent」：一个 Python gateway（约 149 MiB）加一个精心做的 WebUI，可以同时开多个会话、分屏，并接入 15 个以上的聊天软件。PicoClaw 说明自己受它启发而写。[README.md](https://github.com/HKUDS/nanobot/blob/d595697ff98eb1b6cd1c6597fc46b7f27630833f/README.md)

## 压缩一次对话后，哪些内容进入长期记忆

`/compact` 把较早对话的摘要写入 `memory/history.jsonl`。`/dream` 或周期整理再从新摘要中挑选需要修改的常驻文件和知识页。用户可以通过 `/dream-log` 检查 Git 记录。

记忆模块维护上次整理的游标，按游标筛选新增内容，追加历史和运行整理有各自的锁。受限项目聊天和 Agent 自己的工作区有不同写入权限。

**Loom 验收建议**　在两个项目中并发整理，再重复触发一次。检查重复摘要不会反复变成新偏好，并能从改动记录回到产生它的会话。

文档与实现　[memory.md L29](https://github.com/HKUDS/nanobot/blob/d595697ff98eb1b6cd1c6597fc46b7f27630833f/docs/memory.md#L29) · [memory.py L77](https://github.com/HKUDS/nanobot/blob/d595697ff98eb1b6cd1c6597fc46b7f27630833f/nanobot/agent/memory.py#L77) · [memory.py L373](https://github.com/HKUDS/nanobot/blob/d595697ff98eb1b6cd1c6597fc46b7f27630833f/nanobot/agent/memory.py#L373)

[检索该产品的文档](../sources.html#p03) · [官方入口](https://nanobot.wiki/docs/latest) · [官网原始索引](https://nanobot.wiki/llms.txt) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | WebUI（最多四栏分屏）、TUI，两者共用同一个 gateway 和历史 |
| U2 常驻进程 | `nanobot gateway --background`；可装为 systemd / LaunchAgent |
| U3 Agent loop | 自研：`AgentLoop` 负责面向渠道的回合（会话、工作区、上下文、发出消息），`AgentRunner` 负责面向模型的循环（流式、工具调用、停止条件） |
| U4 模型 | OpenRouter、Anthropic、OpenAI、DeepSeek；Codex / Copilot OAuth；Ollama、vLLM、LM Studio |
| U5 渠道 | Telegram、Discord、Slack、飞书、微信、WhatsApp 等 15 个以上 |
| U6 控制面协议 | `MessageBus` 传递入站消息；ACP 客户端接入；Python SDK |
| U7 存储与记忆 | 四层：会话历史 → `memory/history.jsonl` 摘要 → `SOUL.md`、`USER.md`、`memory/MEMORY.md` 常驻记忆 → `memory/wiki/` 按需读取 |
| U8 执行隔离 | 文件树中有 sandbox 相关目录（？未读） |

## 基础功能

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| B1 | 多模型 | ✓ | WebUI 中以「模型预设」配置 |
| B2 | IM 渠道 | ✓ | 可以在聊天中让 nanobot 帮忙接入渠道 |
| B3 | 持久记忆 | ✓ | 见下文 Dream |
| B4 | 工具 | ✓ | MCP presets 与 apps |
| B5 | 技能 | 目录 | 文件树中有 skills |
| B6 | 定时任务 | ✓ | Scheduled Tasks & Triggers |
| B7 | 会话 | ✓ | 多会话分屏；跨会话 `@` 引用 |
| B8 | 审批 | ？ | — |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| A03 | Dream | 对话变长、空闲或 `/compact` 时压缩为摘要；周期性或 `/dream` 时把新摘要提炼进长期记忆；**每次 Dream 的修改用 git 记录在 Agent 工作区，可检查和回滚** | 可借鉴（记忆改动可审计） |
| A13 | 回合中排队 | 流式输出时可以排队后续消息 | 见 ADE A06 |
| A30 | ACP、Python SDK | 可作为 ACP Agent 被其他客户端使用 | 参考 |
| A36 | 远程实例 | 服务器上 `nanobot webui --no-open`，本地 WebUI 通过 Remote Instances 连接 | 参考（iOS 端） |
| — | 跨会话 `@` 引用 | 在一个会话中拉取另一个会话的上下文 | 可借鉴 |
| — | 多栏工作台 | 四栏 BSP 布局，同时 8 个会话流式输出 | 参考 |

## 值得参考的实现

1. **记忆修改走 git**：自动整理的结果可审计、可回滚，解决了「Agent 说记住了但实际没写」的信任问题。文档明确提醒「回复说记住了不等于真的写入」。[memory.md](https://github.com/HKUDS/nanobot/blob/d595697ff98eb1b6cd1c6597fc46b7f27630833f/docs/memory.md)
2. **Loop 与 Runner 分层**：面向渠道的回合编排和面向模型的工具循环分成两个类。Loom 的回合调度（loomd）与各适配器的协议循环也可按此划分职责。[architecture.md](https://github.com/HKUDS/nanobot/blob/d595697ff98eb1b6cd1c6597fc46b7f27630833f/docs/architecture.md)
3. **跨会话 `@` 引用**：Loom 的 Chat 和 Research 可以在输入框中引用另一会话或报告。

## 不宜照搬

- 安装脚本默认 `curl | sh`；README 同时提供了 `--dry-run`，这一点值得学。
- 只有仓库协作者能提交 PR，社区参与方式较封闭。
