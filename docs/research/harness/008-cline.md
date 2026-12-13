# Cline

[cline/cline](https://github.com/cline/cline) @ [`271201e`](https://github.com/cline/cline/tree/271201e0432e841a32e04ed4b00ee95d75cf7624)（2026-12-10）· 72.2k ★ · TypeScript · Apache-2.0

> **初查记录（2026-12-10）**　读取 README、`sdk/README.md`、`apps/cli/README.md` 和 `docs/` 目录列表。

## 定位

起家于 VS Code 扩展，现在是「一个 Agent 内核，五种外壳」：SDK、CLI、VS Code、JetBrains（未开源）、桌面应用（Tauri + Bun sidecar）。[README.md](https://github.com/cline/cline/blob/271201e0432e841a32e04ed4b00ee95d75cf7624/README.md)

## 恢复检查点本身也可能失败

Cline 在工具操作后保留检查点，可查看差异、恢复代码并留下对话。文档描述独立于项目提交历史的影子仓库。恢复前还要保护用户在检查点之后新增的内容。

SDK 的工作树恢复事务临时收起包含未跟踪文件的当前状态，转存私有引用，移出用户可见的 stash 列表。原因是恢复过程可能清理未跟踪文件。事务提供提交和回滚入口。

**Loom 验收建议**　在写回一半时注入失败，验证已跟踪与未跟踪文件均能还原，原有 stash 顺序不变。界面分清“目标恢复失败”和“原状态也未能恢复”。

文档与实现　[checkpoints.mdx L17](https://github.com/cline/cline/blob/271201e0432e841a32e04ed4b00ee95d75cf7624/docs/core-workflows/checkpoints.mdx#L17) · [checkpoint-restore.ts L43](https://github.com/cline/cline/blob/271201e0432e841a32e04ed4b00ee95d75cf7624/sdk/packages/core/src/session/checkpoint-restore.ts#L43) · [checkpoint-diff.ts](https://github.com/cline/cline/blob/271201e0432e841a32e04ed4b00ee95d75cf7624/sdk/packages/core/src/session/checkpoint-diff.ts)

[检索该产品的文档](../sources.html#h08) · [官方入口](https://docs.cline.bot) · [官网原始索引](https://docs.cline.bot/llms.txt) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | TypeScript；npm、VS Code Marketplace、桌面安装包 |
| HU2 核心架构 | 共享 Agent 内核（ClineCore），各外壳调用 |
| HU3 模型层 | Anthropic、OpenAI、Google、OpenRouter、Vercel AI Gateway、本地模型等 |
| HU4 工具执行与隔离 | 本机执行，人工审批或 auto-approve |
| HU5 会话存储 | ？ |
| HU6 前端形态 | VS Code、JetBrains、CLI TUI、桌面 |
| HU7 对外接入 | `cline --json`（NDJSON 事件）；`cline --acp`；Node SDK（自定义工具、流事件、插件） |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1–HB3 | 文件、Shell、检索 | ✓ | 编辑时跟踪 linter、编译错误 |
| HB4 | 权限与审批档位 | ✓ | 默认逐项审批；auto-approve |
| HB5 | 会话续接与历史 | ✓ | — |
| HB6 | 上下文压缩 | ✓ | auto-compact |
| HB7 | 多模型 | ✓ | — |
| HB8 | 项目指令文件 | ✓ | `.clinerules` |
| HB9 | 非交互模式 | ✓ | headless，面向 CI |
| HB10 | MCP 客户端 | ✓ | — |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA02 | Plan / Act | 计划模式只探索和提问，切到 Act 才执行 | 可借鉴 |
| HA11 | 检查点 | `/undo` 回退工作区 | 可借鉴 |
| HA01、HA31 | 子 Agent、Agent 团队 | `features/subagents.mdx`、`cli/agent-teams.mdx` | — |
| HA35 | 定时 Agent | `cline/scheduling.mdx`；桌面也可排程 | 不适用（当前） |
| HA36 | 连接器 | Slack、Telegram、Discord 等 | 不适用 |
| HA16、HA17、HA20 | Hooks、技能、插件 | — | — |
| HA08 | 浏览器 | 浏览网页 | 不适用 |
| HA39 | 遥测 | OTel | — |
| HA42 | IDE 集成 | VS Code、JetBrains | — |
| — | 看板 | `docs/kanban` 任务看板与远程访问 | — |
| — | 多根工作区、Jupyter | — | — |

## 值得参考的实现

- **`--acp` 与 `--json` 并存**：Loom 可以把 Cline CLI 当作一个通用 ACP Agent 接入，不需要专门适配器。[apps/cli/README.md](https://github.com/cline/cline/blob/271201e0432e841a32e04ed4b00ee95d75cf7624/apps/cli/README.md)

## 不宜照搬

- 依赖 IDE 诊断来修正错误，在 Loom 这种非编辑器环境里拿不到。
