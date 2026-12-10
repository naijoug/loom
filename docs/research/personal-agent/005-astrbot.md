# AstrBot

[AstrBotDevs/AstrBot](https://github.com/AstrBotDevs/AstrBot) @ [`a00a06e`](https://github.com/AstrBotDevs/AstrBot/tree/a00a06e7b3a0e308fd4219f245cb295ad4669617)（2026-12-10）· 48.2k ★ · Python · AGPL-3.0

> 只读了 README，并按关键词统计了文件树。README 较短，多数功能只能从目录名推断，表中标为「目录」。

## 定位

「一站式 Agent 聊天机器人平台」，接入 QQ、微信、飞书、钉钉、Telegram、Slack 等 IM。面向个人陪伴、智能客服和社群运营，强调「陪伴与能力不应对立」。生态以插件为中心：3000 多个插件可一键安装。[README.md](https://github.com/AstrBotDevs/AstrBot/blob/a00a06e7b3a0e308fd4219f245cb295ad4669617/README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | Web ChatUI；独立仓库的桌面端 AstrBot-desktop；第三方启动器支持多实例 |
| U2 常驻进程 | uv tool 安装的服务；Docker；宝塔、1Panel、CasaOS 面板部署；雨云一键托管 |
| U3 Agent loop | 内置 agent harness |
| U5 渠道 | IM 适配器；QQ 侧依赖 NapCatQQ 等社区框架 |
| U8 执行隔离 | Agent Sandbox：隔离执行代码和 shell，会话级复用资源 |

## 基础功能

| 编码 | 本产品 | 说明 |
|---|---|---|
| B1 多模型 | ✓ | 主流模型服务 |
| B2 IM 渠道 | ✓ | 国内 IM 覆盖广 |
| B3 记忆 | 目录 | 文件树中有 memory、knowledge |
| B4 工具 | ✓ | 沙箱执行代码与 shell |
| B5 技能 | 目录 | 文件树中有 skills |
| B6 定时 | 目录 | 文件树中有 cron |
| B7 会话 | ✓ | — |
| B8 审批 | 目录 | 文件树中有 permissions |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| A08、A29 | 插件市场 | 3000 多个插件，一键安装 | 不适用 |
| A18 | Agent Sandbox | 隔离执行，会话级复用 | 参考 |
| A22 | 桌面端 | 主要用于 ChatUI，不建议用于服务器场景 | 不适用 |
| A32 | Web ChatUI | — | 不适用 |
| 目录 | 子 Agent、TTS / STT、MCP、computer use、浏览器 | 只在文件树中看到 | — |

## 对 Loom

定位是群聊机器人平台，与 Loom 的本机编码工作台差距最大，参考价值低。唯一可参考的是「同一份服务，桌面端只当 ChatUI 外壳」的部署分层。

## 不宜照搬

- AGPL-3.0，不能借用代码。
