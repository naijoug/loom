# NanoClaw

[nanocoai/nanoclaw](https://github.com/nanocoai/nanoclaw) @ [`0a94186`](https://github.com/nanocoai/nanoclaw/tree/0a94186254c43887db465f2707d8401d42973860)（2026-12-10）· 31.3k ★ · TypeScript · MIT

> **初查记录（2026-12-10）**　只读了 README（v2）。

## 定位

「在自己的容器里安全运行 Agent 的 AI 助手」。作者认为 OpenClaw 有近 50 万行代码，不敢把看不懂的软件交给自己的生活，于是写了一个「小到能看懂」的版本：一个宿主进程，没有自己的微服务，每个 Agent 跑在独立的 Linux 容器里。**默认用 Anthropic 官方 Claude Agent SDK 驱动 Claude**，也可以选 Codex、Cursor、OpenCode。[README.md](https://github.com/nanocoai/nanoclaw/blob/0a94186254c43887db465f2707d8401d42973860/README.md)

## 同一会话连续收到多次唤醒

一次会话可能同时被新消息、定时扫描和上次失败后的重试唤醒。队列合并的是“再检查一遍这个会话”的工作，同一用户的多条消息仍需由上层邮箱保存。

等待中的键再次入队会合并。正在运行时收到通知则记为需要再跑一遍。相同键不并发执行，失败按键从五秒起倍增退避。空闲判断不包括尚未到期的延迟任务。

**Loom 验收建议**　连续到达三条消息且第一条正在处理时，确保所有输入都能被读取。单个会话持续报错时，其他会话仍应及时运行。

文档与实现　[README.md](https://github.com/nanocoai/nanoclaw/blob/0a94186254c43887db465f2707d8401d42973860/README.md) · [reconcile-queue.ts L5](https://github.com/nanocoai/nanoclaw/blob/0a94186254c43887db465f2707d8401d42973860/src/reconcile-queue.ts#L5)

[检索该产品的文档](../sources.html#p09) · [官方入口](https://docs.nanoclaw.dev) · [官网原始索引](https://docs.nanoclaw.dev/llms.txt) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | 聊天软件；终端聊天；`ncl` CLI |
| U2 常驻进程 | 一个 Node 宿主进程（launchd / systemd 服务） |
| U3 Agent loop | 不自研：Claude Agent SDK（默认）、Codex、Cursor、OpenCode 作为 runtime |
| U5 渠道 | 主干只带终端渠道；Slack、Teams、Telegram、Discord、WhatsApp、Signal、iMessage、Matrix、微信、Linear、GitHub 等放在长期存在的 `channels` 分支，以技能方式安装 |
| U7 存储与记忆 | 每个 Agent 组有自己的 `CLAUDE.md`（Codex、Cursor 用 `AGENTS.md`）、记忆和容器 |
| U8 执行隔离 | 每个会话一个 Docker 容器，只能看到显式挂载的目录；bash 在容器内执行 |

## 基础功能

| 编码 | 本产品 | 说明 |
|---|---|---|
| B1 多模型 | 部分 | 通过选择 runtime 决定模型 |
| B2 IM 渠道 | ✓ | 每个渠道可接独立 Agent，也可多渠道共用一个 Agent 或一个会话 |
| B3 记忆 | ✓ | 按 Agent 组隔离 |
| B4 工具 | ✓ | 继承 Claude Code 的工具 |
| B5 技能 | ✓ | 渠道、provider 本身都以技能形式分发 |
| B6 定时任务 | ✓ | 可加「脚本门」：先跑脚本判断有没有活，没有就不唤醒 Agent |
| B7 会话 | ✓ | — |
| B8 访问控制 | ✓ | 容器隔离；凭据网关按 Agent 设策略 |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| A16 | 团队成员 | 在聊天中创建队友，每个有自己的 bot 身份、容器、记忆，共享房间和画布 | 不适用 |
| A17 | 驱动编码 Agent | runtime 本身就是 Claude Agent SDK 或 Codex | 已有 |
| A20 | 凭据网关 | Agent 拿不到原始 API key；出站请求经网关在请求时注入凭据 | 参考 |
| — | Agent 模板 | `ncl groups create --template`：说明 + MCP 工具 + 技能，不含密钥 | 参考（Loom 的 Agent 预设） |
| — | 失败交给编码 Agent | 安装向导某步失败时，交给 Claude Code（或 Codex、OpenCode）诊断后从断点重试 | 可借鉴 |
| — | 「定制 = 改代码」 | 不做配置项，让用户的编码 Agent 直接改 fork | 参考 |

## 值得参考的实现

1. **定时任务的脚本门**：唤醒模型前先跑一个廉价脚本判断是否有新工作，节省额度。Loom 做定时任务时可作为可选前置条件。[docs/scheduled-tasks.md](https://github.com/nanocoai/nanoclaw/blob/0a94186254c43887db465f2707d8401d42973860/docs/scheduled-tasks.md)
2. **诊断交给 Agent**：`loom agent doctor` 检测失败时，可以提供「让 Claude Code 诊断」的按钮，在独立空目录中只读运行。
3. **体量控制**：作为 OpenClaw 的反面，证明「一个宿主进程 + 外部 runtime」足以覆盖核心功能。这与 Loom「loomd + 外部 CLI」的取向相同。

## 不宜照搬

- 安装默认引导注册免费账号并打开门户（「perks」），会上报设备名、邮箱等；Loom 不应要求账号。
- 依赖 Docker Desktop；Loom 作为 Mac 原生 App 不应强制容器。
