# CowAgent

[zhayujie/CowAgent](https://github.com/zhayujie/CowAgent) @ [`bbcd9dd`](https://github.com/zhayujie/CowAgent/tree/bbcd9dd88dce1281f6bf4f7170cfcf7329c28ab0)（2026-12-10）· 48.3k ★ · Python · MIT

> **初查记录（2026-12-10）**　只读了 README（含更新日志）。

## 定位

「开源个人 AI Agent，也是可扩展的 Agent Harness」。主动规划任务、调用工具和技能，靠长期记忆、知识库和自我进化逐渐了解用户。国内 IM 覆盖最全：微信、飞书、钉钉、企业微信、QQ、公众号、微信客服，以及 Telegram、Slack、Discord。另有桌面端、手机 App（iOS / Android / 鸿蒙，公测）和云托管版。[README.md](https://github.com/zhayujie/CowAgent/blob/bbcd9dd88dce1281f6bf4f7170cfcf7329c28ab0/README.md)

## 模型检索服务失败时还剩什么

用户按原词寻找材料和按意思提问可以走同一个入口。记忆管理器把文本切片、检索候选和最后的相关性排序分开，便于替换嵌入模型或重排器。

向量检索不可用时可退到关键词，候选融合之后还有可选重排。重排成功会换用新分数，失败则保留原候选。因此不同路径的分数不能直接当成统一置信度。

**Loom 验收建议**　分别关闭嵌入服务和重排服务，结果页仍应展示能找到的来源，并说明这次只用了哪种检索。检索降级与确实没有资料应有不同提示。

文档与实现　[memory-knowledge.mdx](https://github.com/zhayujie/CowAgent/blob/bbcd9dd88dce1281f6bf4f7170cfcf7329c28ab0/docs/cli/memory-knowledge.mdx) · [manager.py L92](https://github.com/zhayujie/CowAgent/blob/bbcd9dd88dce1281f6bf4f7170cfcf7329c28ab0/agent/memory/manager.py#L92) · [manager.py L943](https://github.com/zhayujie/CowAgent/blob/bbcd9dd88dce1281f6bf4f7170cfcf7329c28ab0/agent/memory/manager.py#L943)

[检索该产品的文档](../sources.html#p04) · [官方入口](https://docs.cowagent.ai) · [官网原始索引](https://docs.cowagent.ai/llms.txt) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | Web 控制台（默认 `:9899`）、macOS / Windows 桌面端（内置后端）、手机 App（可扫码连接电脑上的实例）、`cow` CLI |
| U2 常驻进程 | `cow start / stop / status / logs` 管理服务 |
| U3 Agent loop | 自研 Agent Core：渠道 → 规划 / 推理（记忆、知识、工具、技能）→ 模型 → 原渠道返回 |
| U4 模型 | 十几家；聊天、视觉、生图、ASR / TTS、embedding 可分别指定厂商；可用 Codex 订阅 |
| U5 渠道 | 一个实例同时服务多个渠道，多数在 Web 控制台中接入 |
| U7 存储与记忆 | 三层记忆：对话上下文 → 每日记忆 → `MEMORY.md`；关键词 + 向量混合检索；向量后端可替换 |

## 基础功能

B1–B8 均在 README 中可见：会话级权限模式（2.1.7）、`web_password` 保护控制台、手动创建定时任务（2.1.8）、`/skill list` / `/skill search`。

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| A03 | Deep Dream | 每晚把零散记忆提炼为长期条目，并生成叙事日记 | 不适用 |
| A05 | 个人知识库 | 按主题整理成 Markdown wiki，维护交叉引用，Web 控制台可浏览知识图谱 | 参考（Research 报告的组织方式） |
| A07 | Self-Evolution | 自动回顾对话：改进技能、跟进未完成任务、整合记忆与知识 | 不适用 |
| A08 | Skill Hub | 自有市场，也能从 GitHub、ClawHub、URL 安装；`skill-creator` 在对话中生成技能 | 不适用 |
| A15、A16 | 子 Agent、Agent 团队 | 每个 Agent 有自己的角色、模型、技能、知识和工作区，可在同一对话中协作 | 不适用（当前） |
| A22、A23 | 桌面与手机 | 手机 App 可本机运行 Agent，也可扫码连接电脑或服务器上的实例 | 参考（iOS 端配对） |
| A30 | Agent Chat API、嵌入式聊天窗 | 2.2.1、2.2.2 | 不适用 |
| — | 上下文用量可视化 | 2.1.8 | 可借鉴 |
| — | 产物中心（Artifacts） | 2.2.1 | 参考 |

## 值得参考的实现

- **扫码连接**：手机 App 扫码连接电脑上的实例，与 Loom iOS 端「通过 loomd 与 Mac 通信」的规划一致。
- **上下文用量可视化**：每个会话显示上下文占用，适合加到 Loom 的会话头部。

## 不宜照搬

- 默认模型推荐自家「CowAgent 模型服务」和 LinkAI 平台，一键安装脚本也从 `cdn.link-ai.tech` 下载。
- 控制台公网暴露只靠一个密码。
