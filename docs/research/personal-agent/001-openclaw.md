# OpenClaw

[openclaw/openclaw](https://github.com/openclaw/openclaw) @ [`89cbe08`](https://github.com/openclaw/openclaw/tree/89cbe08034664da20a915755da54b84477738d7b)（2026-12-10）· 396.0k ★ · TypeScript（Node Gateway；Swift / Kotlin 客户端）· MIT

> **初查记录（2026-12-10）**　仓库约 6.5 万个文件，没有完整下载。读了 README，以及 `docs/concepts/`（architecture、agent-runtimes、features、memory、soul、dreaming、standing-intents、queue-steering）、`docs/tools/`（exec-approvals、self-learning）、`docs/automation/cron-jobs.md`、`docs/platforms/macos.md`；其余只看了目录和文件名。

## 定位

「你的助手，在你的设备上，在你的聊天软件里」。一个本机 Gateway 常驻运行，接入 20 多个 IM 渠道和 macOS、iOS、Android、Windows、Linux 原生 App。模型和 Agent harness（Claude、Codex、本地模型）都是可替换的插件。由 OpenClaw Foundation（501(c)(3)）维护，没有付费层。前身是 Clawdbot、Moltbot（见 [cloudflare/moltworker](https://github.com/cloudflare/moltworker) 的仓库描述）。这一类产品就是由它带火的，后来者大多拿它做对比。[README.md](https://github.com/openclaw/openclaw/blob/89cbe08034664da20a915755da54b84477738d7b/README.md)

## 个人助手如何持续工作

**渠道与设备 → Gateway 路由 → 内置或插件运行时 → 工具与事件**

[运行时与源码分层](../harness/001-openclaw.md) · [按主题查阅资料](../sources.html#h01)

| 个人助手能力 | 使用过程和边界 |
|---|---|
| 多人及多渠道 | 绑定决定由哪个助手响应，会话键决定哪些消息共享历史。家庭共用实例时，先决定私聊按账号还是对端隔离，再选共享哪些目录。 |
| 主动工作 | 心跳适合定期判断有无值得打扰的变化，Cron 用于确定的时间或周期。独立任务应指定投递目标，不能把任务结束直接算成通知已送达。 |
| 记忆管理 | 工作区文件适合用户查看与编辑，索引负责检索。临时会话历史、整理后的个人资料和设备上的权限要分别处理。 |
| 跨设备 | Gateway 持有会话和路由状态，节点执行相应设备的能力。看到聊天记录不保证目标设备在线，也不保证该设备批准了本次动作。 |
| 能力扩展 | 技能说明告诉模型何时使用工具，插件负责实际接入。换运行时后要重新确认工具集、沙箱、审批和上下文策略。 |

运行依次经过渠道选路、会话定位、上下文装配、工具执行和消息投递。下方记忆案例沿用本篇固定版本，运行时篇的源码使用另一个明确标注的提交。

## 长期记忆中如何找回一条具体决定

用户问“上次为什么停掉某个任务”时，项目名适合关键词匹配，换一种说法的原因更适合语义检索。记忆文件、后台整理与本次取回的片段有不同的更新时点。

混合检索合并向量与关键词候选，保留来源范围，还可引入时间衰减和多样性处理。代码区分原始向量候选和后来补分的纯关键词命中，全部加权结果都不理想时还有词法回退。

**Loom 验收建议**　在两份笔记里放入相同项目名和不同日期的决定。展示最终引用的文件、范围与更新时间，允许回到原文判断结论是否过期。

文档与实现　[memory.md L40](https://github.com/openclaw/openclaw/blob/89cbe08034664da20a915755da54b84477738d7b/docs/concepts/memory.md#L40) · [hybrid.ts L84](https://github.com/openclaw/openclaw/blob/89cbe08034664da20a915755da54b84477738d7b/extensions/memory-core/src/memory/hybrid.ts#L84) · [hybrid.ts L312](https://github.com/openclaw/openclaw/blob/89cbe08034664da20a915755da54b84477738d7b/extensions/memory-core/src/memory/hybrid.ts#L312)

[检索该产品的文档](../sources.html#h01) · [官方入口](https://docs.openclaw.ai) · [官网原始索引](https://docs.openclaw.ai/llms.txt) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | macOS 菜单栏 App（Swift，需 macOS 26.2+）、iOS / Android 节点、浏览器 Control UI、CLI、TUI、WebChat |
| U2 常驻进程 | 每台主机一个 Gateway daemon，默认监听 `127.0.0.1:18789`；`openclaw onboard --install-daemon` 装为后台服务 |
| U3 Agent loop | 内置 `openclaw` runtime（基于 pi）；插件 harness：`codex`、`copilot`、`muse`；CLI 后端：`claude-cli`。文档区分 provider、model、runtime、channel 四层 |
| U4 模型 | 上百个 provider 插件；Codex 等订阅可经 OAuth 登录；vLLM、Ollama、llama.cpp 等本地端点 |
| U5 渠道 | Telegram、WebChat、A2A、Reef 随核心安装；Discord、Slack、WhatsApp、iMessage、Signal、飞书、Teams 等为官方插件；微信等为外部插件 |
| U6 控制面协议 | WebSocket + JSON。首帧必须是 `connect`；之后是 `req` / `res` / `event` 三种帧，入站帧按 JSON Schema 校验；设备以 `role: node` 连接并声明能力 |
| U7 存储与记忆 | 工作区 Markdown（`SOUL.md`、`USER.md`、`MEMORY.md`）；Agent 级 SQLite（standing intents 等） |
| U8 执行隔离 | 默认在宿主执行主会话工具；可配置沙箱；节点执行受 exec approvals 约束 |

## 基础功能

| 编码 | 基础功能 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 多模型 | ✓ | provider、model、runtime 分层；模型故障时切换 | 不适用（Loom 交给各 CLI） |
| B2 | IM 渠道 | ✓ | 群聊按 @ 激活；私信默认要求配对 | 见「值得参考」第 4 条 |
| B3 | 持久记忆 | ✓ | 只有写进 Markdown 的才算记住，「没有隐藏状态」；每个文件有来源记录，来源不可信的文件不自动载入 | 不适用 |
| B4 | 工具 | ✓ | exec、浏览器、网页搜索、apply-patch、PDF、图片 / 视频生成等 | — |
| B5 | 技能 | ✓ | 内置、托管、工作区三类技能；ClawHub 分享 | — |
| B6 | 定时任务 | ✓ | `openclaw automations`：一次性、周期、webhook、Gmail PubSub；结果投递到渠道或 webhook | 可借鉴 |
| B7 | 会话 | ✓ | 私聊合并进共享的 `main`，群聊默认隔离 | — |
| B8 | 审批与访问控制 | ✓ | exec approvals：deny / allowlist / ask / auto / full；审批只能收紧配置，不能放宽 | 可借鉴 |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| A01、A02 | 人格与用户画像 | `SOUL.md` 决定语气；`USER.md` 记偏好，单独的小额度预算 | 不适用 |
| A03 | Dreaming | 默认开启的后台记忆整理，分 light、deep、REM 三阶段，写 Dream Diary | 不适用 |
| A06 | Standing intents | 事件条件触发的「前瞻记忆」，存 SQLite，只有渠道 owner 能创建；文档区分时间触发、事件触发、长期愿望三档 | 不适用 |
| A07、A08 | 自学习技能 | 前台 Agent 修补误导它的技能；后台回顾对话沉淀技能；30 天未用归档；可改成 `propose` 模式先出草稿 | 不适用 |
| A09 | 迁移 | `migrate-claude`、`migrate-hermes` 插件 | 参考（导入原生会话） |
| A12 | goal 工具 | 持续目标 | 见 ADE A23 |
| A13 | Steering queue | 详见「值得参考」 | 可借鉴 |
| A15、A16 | 子 Agent、多 Agent 路由 | 按工作区或发送者隔离会话；swarm、并行专家通道 | 不适用（当前） |
| A17 | 驱动外部 Agent | Codex harness、ACP agents（`acpx`） | 已有 |
| A22–A25 | 原生 App 与设备节点 | 菜单栏 App 有 Quick Chat（⌥Space）、通知、语音、hosted widget 面板；iOS / Android 节点提供相机、录屏、定位、语音唤醒 | 可借鉴（Quick Chat） |
| A26 | 浏览器 / 计算机使用 | 浏览器控制、Chrome 扩展、computer-use 节点 | 不适用 |
| A30 | 对外接口 | A2A、admin HTTP RPC | 已有 `loom` CLI |
| A33 | 用量 | usage tracking | 见 ADE A14 |
| A34 | 多人 | 同一个 Gateway 可改成 multiplayer claw，只差配置 | 不适用 |

## 值得参考的实现

1. **Gateway 协议**：一个常驻进程管全部会话和渠道，所有客户端和设备都连同一个 WebSocket；首帧握手后 `hello-ok` 返回可调用方法和事件列表，用于发现能力。Loom 的 loomd + Unix socket 是同一模式，可以借鉴「握手返回能力清单」和「设备以节点角色连接」，为 iOS 端做准备。[architecture.md](https://github.com/openclaw/openclaw/blob/89cbe08034664da20a915755da54b84477738d7b/docs/concepts/architecture.md)
2. **Steering queue 的边界规则**：新消息到达时，顺序执行的工具调用在每次开始前检查 steer；已在运行的工具不打断，未开始的尾部跳过，并补一个合成结果「Skipped to process an incoming message.」，保证每个工具调用都有配对的结果；并行批次不设检查点。Loom 做回合中 steer（ADE A06）时，可直接采用这套规则。[queue-steering.md](https://github.com/openclaw/openclaw/blob/89cbe08034664da20a915755da54b84477738d7b/docs/concepts/queue-steering.md)
3. **审批只能收紧**：有效策略取配置与审批状态中更严格的一方，宿主本地设为 `ask: "always"` 就始终询问。适合用来规范 Loom 三档权限与各 CLI 自身配置的关系。[exec-approvals.md](https://github.com/openclaw/openclaw/blob/89cbe08034664da20a915755da54b84477738d7b/docs/tools/exec-approvals.md)
4. **定时任务投递**：任务可投递到渠道、webhook 或不投递；Control UI 侧栏右键可复制、删除任务。Loom 在 loomd 加定时任务时，投递目标可以是系统通知或会话。[cron-jobs.md](https://github.com/openclaw/openclaw/blob/89cbe08034664da20a915755da54b84477738d7b/docs/automation/cron-jobs.md)
5. **菜单栏 Quick Chat**：⌥Space 打开 Spotlight 式输入框，直接发到主会话，不用打开完整窗口。[macos.md](https://github.com/openclaw/openclaw/blob/89cbe08034664da20a915755da54b84477738d7b/docs/platforms/macos.md)

## 不宜照搬

- 体量过大（Moltis 统计约 110 万行应用代码），NanoClaw 作者正是因为看不懂才重写；Loom 应保持小而可审计。
- 主会话工具默认在宿主执行，要靠用户自己配置沙箱。
- 每日更新检查默认开启，并上报版本和平台信息。
