# Loom Bot：常驻个人助理（MVP）

状态：MVP 已实现并分阶段提交（2026-12-15）：`a596fd3` 核心、`289dac3` CLI、`2737b5a` App。实施记录见第 7 节。

## 1. 目标

参照 Grok Bot（`com.anysphere.sand`，「Grok Bot desktop agent」：菜单栏、快捷唤起、语音、会议记录、本机执行）与 [个人 Agent 调研](../../research/personal-agent-feature-report.md)，在 Loom 里做一个常驻的个人助理：

- 有身份与长期记忆，跨对话记得用户和之前的事；
- 能主动按时间做事（定时任务）；
- 引擎可选：Loom Agent（任意服务商/模型），或本机已装的 Codex、Claude Code、OpenCode、ACP；
- 桌面端与命令行都能用，全部 Swift 实现，复用 `loomd`。

不做（本期）：IM 渠道、语音与会议记录、多用户、全局热键（见第 6 节）。

## 2. 为什么能直接建在现有运行时上

Bot 的一次对话就是一个普通的 Loom Chat 会话，项目目录是 bot 的工作区。因此审批、引导、压缩、排队、检查点、用量、系统通知、`loom` 命令行全部直接可用，bot 层只需要补「身份与记忆文件」「固定会话」「定时触发」三件事。这与调研结论一致：个人 Agent 正在把 Claude Code / Codex 当运行时（调研 §3.1），工作区 Markdown 是记忆的事实标准（§3.2），定时任务是对 Loom 价值最高的一项（§9 第 1 条）。

## 3. 设计

### 3.1 数据

| 位置 | 内容 |
| --- | --- |
| `bots` 表 | `id`、名称、引擎（`Agent`）、模型、权限档（`ask`/`auto`/`full`）、当前会话 ID |
| `bot_tasks` 表 | 任务 ID、所属 bot、标题、提示词、计划（`every 30m`、`every 2h`、`daily 09:00`、`weekdays 09:00`）、启用、下次时间、上次运行与结果 |
| `<资料目录>/bots/<id>/` | bot 工作区：`SOUL.md`（人格）、`USER.md`（用户画像）、`MEMORY.md`（长期笔记），以及每轮前生成的 `AGENTS.md`、`CLAUDE.md` |

### 3.2 记忆怎样进入上下文

每轮开始前，`Store.send` 发现会话属于某个 bot，就把 `SOUL.md`、`USER.md`、`MEMORY.md` 与工作规则合成为 `AGENTS.md` 和 `CLAUDE.md`。Loom Agent 读 `AGENTS.md` 进系统提示，Codex 原生读 `AGENTS.md`，Claude Code 原生读 `CLAUDE.md`，因此三种引擎拿到同一份身份与记忆，不需要各自适配。规则要求 bot 把长期有用的事实写回 `MEMORY.md`、把用户偏好写回 `USER.md`，这两个文件都在它的工作区里，「问我」档下编辑照常走审批。

### 3.3 引擎

- 换服务商或模型（同一引擎）：沿用当前会话，清空原生句柄，用 Loom 的有限回放续上。
- 换引擎（例如 Loom Agent → Claude Code）：开一个新会话，旧会话保留为历史；记忆在文件里，不会丢。

### 3.4 定时任务

`loomd` 每 30 秒检查一次到期任务：先在同一事务里把下次时间推进（不会重复触发），再向 bot 会话发起一轮，消息以「[定时任务] 标题」开头。bot 正在运行时改为排入下一轮队列。结果写进 bot 会话，未读和失败状态沿用现有的侧栏、Dock 角标与系统通知。无人值守时，「问我」档遇到写操作：App 在线就弹审批，不在线就拒绝并在回答里说明。

### 3.5 协议（能力 `bot`）

| 方法 | 作用 |
| --- | --- |
| `bot.list` | 全部 bot（首次调用时创建默认的「Loom」） |
| `bot.open {id}` | 准备工作区与会话，返回 bot（含会话 ID） |
| `bot.save {bot}` | 改名称、引擎、模型、权限档 |
| `bot.file.get/set {id, name}` | 读写 `soul`、`user`、`memory` |
| `bot.task.list/save/delete/run` | 定时任务的增删改与立即运行 |

### 3.6 客户端

- **CLI**：`loom bot list | ask | set | memory | task add|list|remove|run`。`loom bot ask` 与 `loom agent run` 一样在终端流式输出、逐次审批。
- **App**：侧栏「Bot」入口打开 bot 会话（不再出现在普通对话列表）；页头显示 bot 名称与引擎，「记忆」面板编辑三份文件，「定时任务」面板增删任务与立即运行；菜单栏面板加「问 Bot」输入框。

## 4. 阶段与提交

| 阶段 | 内容 | 验证 |
| --- | --- | --- |
| B1 | `Bot` 模型、工作区文件、上下文生成、`bot.*` 协议、DaemonClient | 单测：默认 bot、文件读写、AGENTS.md 生成、换引擎换会话 |
| B2 | 定时任务（解析、到期认领、触发与排队）、CLI | 单测：计划解析与下次时间、到期只触发一次；Magpie 实测 `loom bot ask` 与定时任务 |
| B3 | App：侧栏入口、bot 页头、记忆与任务面板、菜单栏「问 Bot」 | Loom Dev 预览目视检查 |
| B4 | 架构文档、计划实施记录 | — |

## 5. 风险

- Claude Code 的受限参数会使它不读 `CLAUDE.md`。2026-12-23 起由适配器以 `--append-system-prompt` 显式传入（见[运行时 · 项目规则](../../architecture/runtime.md#项目规则)），假 Claude 验证内容到达进程，真实 Claude Code 未验证。
- 定时任务用 bot 的权限档。`full` 下无人值守执行命令，设置页需明确提示。
- Bot 工作区默认只允许在自己的目录内写；要它整理别处的文件，需要「全部授权」或在对话里指明路径后批准。

## 6. 后续

全局热键唤起（⌥Space）、系统通知直达 bot 回答、记忆的后台整理（调研中的 Dreaming）、IM 渠道、语音输入。

## 7. 实施记录（2026-12-15）

| 阶段 | 提交 | 验证 |
| --- | --- | --- |
| B1+B2 核心 | `a596fd3` | `BotTests` 6 项：默认 bot 与工作区、AGENTS.md / CLAUDE.md 合成、换引擎开新会话与换模型沿用、计划解析与下次时间（含工作日跳过周末）、到期只认领一次、Loom Agent 系统提示含记忆；并用真实 `loomd` 子进程跑通 `bot.task.run`（假 Claude 引擎） |
| CLI | `289dac3` | Magpie 实测：`loom bot ask` 告知偏好后 bot 自己写入 `USER.md`；换引擎再换回得到全新会话，不用工具仍答对偏好（只能来自记忆文件）；`loom bot task add/run` 在 bot 会话里执行并引用记住的编辑器 |
| App | `2737b5a` | Loom Dev 预览目视检查：侧栏 Bot 入口、bot 会话、记忆面板显示 bot 写下的 `USER.md`、任务面板新增并立即运行任务（回答出现在对话里）。截图在 `.designs/loom-bot-2026-12-15/`（不入库） |

全部 `swift test` 107 项通过（1 项按条件跳过），`scripts/debug.sh build` 通过。

**实施中修正**：`bot.task.run` 起初在写请求的 SQLite 事务里启动回合，回合自身的写入等待该事务，测试卡死；改为与 `run.start` 一样在事务外执行。bot 换引擎后旧会话仍出现在普通列表，改为按工作区项目整体隐藏。

**未验证**：菜单栏「问 Bot」（菜单栏面板在预览中没有驱动）；真实 Claude Code 与 Codex 作为 bot 引擎时是否按生成的 `CLAUDE.md` / `AGENTS.md` 行事（传入方式见第 5 节）；XCUITest 未运行（会接管桌面输入）。
