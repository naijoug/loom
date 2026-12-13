# Brigade

[spinabot/brigade](https://github.com/spinabot/brigade) @ [`6aa84b6`](https://github.com/spinabot/brigade/tree/6aa84b6ba9c749951a2f6801f887bfdc1d86bdc8)（2026-12-10）· 11.4k ★ · TypeScript（Node 22.12+）· MIT

> **初查记录（2026-12-10）**　读了 README 的 Why、Features 两节。

## 定位

「企业级技术打造的个人智能」：一组挂在真实组织架构上的 Agent，共享同一个长期记忆 Tideline，互相委派，可中途换模型而不丢线索。默认是小型文件系统安装，也可切换到自托管 Convex 数据库。不需要账号，无遥测；可直接复用已登录的 Claude Code 或 Codex CLI 会话。[README.md](https://github.com/spinabot/brigade/blob/6aa84b6ba9c749951a2f6801f887bfdc1d86bdc8/README.md)

## 手机发起的操作应在哪里审批

通过聊天渠道发起任务时，用户可能根本没打开 TUI。审批路由将请求送回原来的对话，在普通消息分派之前尝试识别确认答复，避免把“同意”再次当成模型输入。

适配器在启动时注册发送方法。渠道、对话与 Agent 信息随回合传递。按钮回调还要匹配审批 ID 和操作者。会话中止时可以按请求 ID 清掉待决项。

**Loom 验收建议**　同一个聊天对象同时与两个 Agent 工作时，旧按钮不能批准后来出现的新请求。终止会话后再次点击，应给出过期提示。

文档与实现　[README.md](https://github.com/spinabot/brigade/blob/6aa84b6ba9c749951a2f6801f887bfdc1d86bdc8/README.md) · [approval-router.ts L1](https://github.com/spinabot/brigade/blob/6aa84b6ba9c749951a2f6801f887bfdc1d86bdc8/src/agents/channels/approval-router.ts#L1) · [approval-bridge.ts](https://github.com/spinabot/brigade/blob/6aa84b6ba9c749951a2f6801f887bfdc1d86bdc8/src/agents/approval-bridge.ts)

[检索该产品的文档](../sources.html#p16) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | 聊天 TUI；WhatsApp、Telegram、Slack、Discord、iMessage、BlueBubbles；手表、Meta 眼镜、Quest |
| U2 常驻进程 | gateway |
| U4 模型 | Claude、GPT、Gemini、Llama、Ollama；可用 Claude / ChatGPT / Copilot 订阅登录 |
| U5 渠道 | 统一的渠道适配器契约，共享入站管线：访问控制、去重、中止触发、审批路由 |
| U7 存储与记忆 | `~/.brigade/` 下的文件，或自托管 Convex |

## 功能

| 编码 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|
| B5 | ✓ | 放一个含 `SKILL.md` 的目录，下一回合即被发现；六个发现根按优先级合并，按 OS、所需二进制、环境变量过滤；内置 56 个 | 参考 |
| B6 | ✓ | cron 表达式（IANA 时区、错峰）、固定间隔、一次性；负载可以是主会话中的系统事件、隔离会话中的完整回合，或一段 shell 脚本；重启后保留 | 参考 |
| B8 | ✓ | 特权操作等待批准；Telegram 内联按钮审批 | 参考 |
| A03、A04 | ✓ | Tideline：事实存 `facts.jsonl` 并标注来源（owner 或渠道里的其他人），分三档衰减，写入时去重；BM25 + 向量混合召回、类型化链接图、每晚反思整合 | 不适用 |
| A15 | ✓ | `spawn_agent` / `spawn_agents`；深度上限 3、子 Agent 数上限 5；中止级联；子 Agent 全部结束后唤醒父 Agent | 参考 |
| A16 | ✓ | 组织架构（成员、部门、汇报线），据此推导 A2A 消息权限；`brigade org show / explain / doctor` | 不适用 |
| A21 | 部分 | 来源写入门：不可信来源不能覆盖用户的身份和偏好；自动召回只注入来源匹配的事实 | 参考 |
| A28 | ✓ | 提供 MCP 记忆服务器 | 不适用 |
| A31 | ✓ | Composio 1000+ 应用连接器，仅 owner 可用 | 不适用 |
| A36 | ✓ | `brigade expose`：经 Cloudflare 或自建中继（bore、frp、sish）暴露到公网 | 不适用 |

## 值得参考的实现

- **记忆按来源隔离**：群聊里别人说的话不会被当成用户本人的偏好。Loom 若以后从 IM 接收指令，必须区分 owner 和其他发送者。
- **子 Agent 的上限与中止级联**：深度、数量都有默认上限，父 Agent 中止时一并中止子 Agent。

## 不宜照搬

- README 宣传风格夸张（「Bloody Benchmark」把实例直接暴露到公网测试）。
