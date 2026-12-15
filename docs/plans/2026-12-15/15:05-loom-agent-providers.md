# Loom Agent 与模型服务商

状态：底层已在工作树实现（2026-12-15），未提交。第 6 节为同日第二轮：Loom Agent 设为默认、`loom agent run`、skill 与提示模板。五套界面方案用户都不满意，暂不实施。

## 1. 目标

- 除了驱动本机已安装的 Agent（Codex、Claude Code、OpenCode、ACP），Loom 自带一个 Agent：**Loom Agent**，在 `loomd` 里直接调用模型 API，参照 [pi](../../research/harness/005-pi.md) 的最小 harness 实现。
- 模型来源统一叫**服务商（provider）**：本机中转（如 Magpie、CLIProxyAPI、LiteLLM）、Ollama，以及填 API Key 的 DeepSeek、OpenAI、Gemini、Anthropic、OpenRouter。
- Loom Agent 复用现有回合、审批、检查点、用量、续接与 Research 引用校验，不另起一套。

## 2. 设计

| 部分 | 做法 | 代码 |
| --- | --- | --- |
| 服务商 | `ModelProvider`：ID、名称、协议（`openai` = Chat Completions，`anthropic` = Messages）、Base URL、可选环境变量名、模型列表、默认模型。存 `model_providers` 表；Key 只存 `runtime-v2/provider-keys.json`（0600），从不回传客户端。公网只允许 https，明文 http 限本机与内网 | [ModelProvider.swift](../../../src/Core/LoomCore/Providers/ModelProvider.swift) |
| 协议 | 两种协议覆盖全部预设：Gemini 走官方 OpenAI 兼容端点；DeepSeek 推理内容随工具调用回传 `reasoning_content` | [ModelClient.swift](../../../src/Core/LoomCore/Providers/ModelClient.swift) |
| 流式读取 | `URLSession` 委托收字节，工作线程逐行读 SSE，每行之间检查取消、超时、审批 | [ModelStream.swift](../../../src/Core/LoomCore/Providers/ModelStream.swift) |
| Agent 身份 | `Agent.loom`，原始值 `loom`；会话模型写成「服务商/模型」，如 `deepseek/deepseek-chat`。有任一服务商即视为可用 | [Agent.swift](../../../src/Core/LoomCore/Models/Agent.swift) |
| 循环 | 发历史与工具 → 流式输出文字 → 执行工具 → 追加结果 → 重复，直到模型不再调用工具；单回合最多 64 次模型请求；历史超约 60 万字符时省略最早的工具输出 | [LoomAgent.swift](../../../src/Core/LoomCore/Agents/LoomAgent/LoomAgent.swift) |
| 工具 | 只读：`Read`、`LS`、`Grep`；可写 Chat 另有 `Edit`、`Write`、`Bash`。名称与参数沿用 Claude Code，审批卡、会话级允许、工具分组无需特判。路径限制在项目内（全部授权除外） | [LoomTools.swift](../../../src/Core/LoomCore/Agents/LoomAgent/LoomTools.swift) |
| 权限 | 只读 / 问我 / 全部授权；不支持自动审核。问我时 Edit、Write、Bash 经 `PermissionBroker` | 同上 |
| 会话续接 | 每个原生会话一份 `runtime-v2/loom-agent/<id>.json`（0600）。原生句柄有效时载入完整历史，否则用 Loom 的有限回放提示重建 | 同上 |
| 协议与命令行 | 能力 `providers`；方法 `provider.list/save/delete/test/models`；`agent.models`、`agent.doctor`、`agent.testModel` 支持 `loom`。CLI `loom provider list|presets|add|remove|test|models`，Key 用 `--key-stdin` 读入 | [ProviderAccess.swift](../../../src/Core/LoomCore/Providers/ProviderAccess.swift)、[ProviderCommands.swift](../../../src/macOS/CLI/Commands/ProviderCommands.swift) |
| 设置页 | 「模型服务商 · LOOM AGENT」分区：列表、预设、编辑、测试、删除 | [ProviderSettings.swift](../../../src/macOS/App/Features/Settings/Components/ProviderSettings.swift) |

## 3. 验证

- `swift test`：90 项通过，1 项按条件跳过。新增 [LoomAgentTests](../../../src/Core/Tests/LoomAgentTests.swift)：服务商校验与 Key 文件权限、模型引用、Anthropic 工具结果合并、工具路径限制、完整循环加原生续接（URLProtocol 桩）、无审批客户端时拒绝写操作。
- `swift build`、`scripts/debug.sh build` 通过。
- 真实服务（临时 `LOOM_DATA_DIR` 与项目副本，本机 Magpie `127.0.0.1:3425`，无需 Key）：
  - OpenAI 协议 `auto/deepseek-flash`：全部授权下 Read → Edit → Bash 改文件并运行；下一轮原生续接；问我模式经 `loom permit allow` 批准 Edit 后写入。
  - Anthropic 协议 `auto/claude-haiku-4-5`：Grep、LS 正常。
  - Research（只读）：答案带 `loom-src:` 引用并通过校验。
- 未验证：DeepSeek、OpenAI、Gemini、Anthropic 官方端点（没有用他们的 Key）；App 内设置页与选择器未目视检查（预览与已安装 App 同一 Bundle ID，为免误操作没有驱动窗口）。

## 4. 待做

1. 输入框 Agent 选择器按「本机 Agent / Loom Agent · 服务商」分组（见设计稿第 5 张）。现在 Loom Agent 作为一项出现，模型面板列出全部「服务商/模型」。
2. 把服务商注入 Claude Code（`ANTHROPIC_BASE_URL`）与 Codex（`OPENAI_BASE_URL`），每次运行临时注入，不改全局配置。
3. ~~上下文压缩改为 pi 式摘要~~（第 7 节已实现）。
4. ~~中途引导（steer）~~（第 8 节已实现）；跟进（follow-up）即 Loom 已有的下一轮队列。
5. OpenAI Responses 协议、Gemini 原生协议（按需）。

## 5. 界面方案

设计稿（Loom 深色风格，五张）：<https://claude.ai/artifact/FdfWJXqFQwuFwgS3FcFnHg>

- A 统一列表，模式放进输入框（推荐，改动最小）
- B 左侧活动栏
- C 项目优先的树
- D 首页启动台
- Agent 选择器：本机 Agent 与 Loom Agent 服务商同一面板

## 6. 第二轮（2026-12-15）：默认 Agent、命令行入口、skill 与提示模板

用户要求：Loom Agent 作为默认 Agent，需要配置 API，与本机 Agent 平级；选哪个 Agent 干活都能经 `loom` 命令行调用；参照 pi 的最小实现，补上 skill 管理和命令。

### 6.1 改动

| 项 | 做法 |
| --- | --- |
| 默认 Agent | `agent.list` 把 Loom Agent 排第一，`chat new` 不带 `--agent` 时取第一个可用的。App 新建页默认选 Loom Agent；没有服务商时它仍在输入框的 Agent 列表里，空白页提示「添加服务商」并跳到设置 |
| `loom agent run` | 一次性任务，类似 `pi -p`：任务写成参数或 `--question`/`--stdin`；默认登记当前目录为项目、用 Loom Agent、权限「问我」（终端里逐次确认，非终端时拒绝写操作）；`--continue` 续用该项目里同一 Agent 的最新对话；`--agent` 可换成任何已装 Agent。走 `loomd`，所以对话同时出现在 App 里 |
| Skill | pi / Agent Skills 格式：目录内 `SKILL.md`，frontmatter `name`、`description`、`disable-model-invocation`。来源依次为项目 `.agents/skills`（向上到仓库根）、项目 `.loom/skills`、Loom 管理的 `<资料目录>/skills`、`~/.agents/skills`，同名取先发现的。系统提示列出名称、说明与路径（约 32 KB 封顶），模型按需用 Read 读取；skill 目录对只读工具开放。`/skill:name 参数` 强制载入 |
| 提示模板（命令） | pi 格式：项目 `.loom/prompts/*.md` 与 `<资料目录>/prompts/*.md`，文件名即命令名，`description`、`argument-hint`；支持 `$1`、`$@`、`$ARGUMENTS`、`${1:-默认}`、`${@:-默认}`、`${@:N}`、`${@:N:L}` 和 pi 的引号规则。在 `Store.send` 里展开，回合记录保留原输入，另记一条 `runtime` 事件 |
| 管理 | `loom skill|prompt list|new|add|remove`，经 `loomd` 的 `resource.*`（能力 `agentResources`）。`new` 生成模板，`add` 复制到 Loom 管理目录，`remove` 只移除管理目录里的项并放入废纸篓 |

`~/.claude/skills` 不默认载入（本机有 35 个，`~/.agents/skills` 有 67 个，全部进入系统提示太大），需要时用 `loom skill add` 复制。

### 6.2 验证

- `swift test`：94 项通过（1 项按条件跳过），`LoomAgentTests` 共 10 项，新增模板参数（按 pi 文档的例子）、skill 发现与覆盖顺序、资源管理、循环中的 skill 目录与模板展开。测试把个人 skill 目录指向临时目录。
- `scripts/debug.sh build` 通过。
- Magpie 实测（临时资料目录与项目副本）：`loom agent run /explain main.py` 展开项目模板并回答；`loom agent run --continue …` 续用同一对话，模型自行读取项目外的 `commit-style` skill 并按其格式回答。

### 6.3 pi 最小实现对照：Swift 原生是否可行

可行。pi 的核心不依赖 Node 特有能力，Loom 已用 Swift 实现其主体：

| pi 部分 | pi 做法 | Loom（Swift） | 状态 |
| --- | --- | --- | --- |
| 统一模型层 `pi-ai` | 多 provider、流式、工具调用 | `ModelClient`：OpenAI Chat Completions、Anthropic Messages 两种协议覆盖常用服务商 | 已实现；Responses、Gemini 原生协议待做 |
| Agent 循环 `pi-agent-core` | 消息 + 工具 + 结果循环 | `runLoomAgent` | 已实现 |
| 工具 | read、bash、edit、write（另有 grep、find、ls） | Read、LS、Grep、Edit、Write、Bash | 已实现；find/glob 未单独提供 |
| 权限 | 无，建议容器隔离 | 复用 Loom 审批：只读 / 问我 / 全部授权 | 比 pi 多 |
| 会话 | JSONL 会话树（分支） | 每会话一份 JSON 历史，线性 | 已实现线性；分支待做 |
| 压缩 | 固定小节摘要 | 同格式摘要，见第 7 节 | 已实现；分割回合的双摘要未做 |
| Skill | Agent Skills 规范，按需载入 | 同格式、同载入方式 | 已实现 |
| 提示模板 | `/name` 加参数替换 | 同语法 | 已实现 |
| 中途消息 | steer、follow-up | steer 见第 8 节；follow-up 用 Loom 的下一轮队列 | 已实现 |
| 扩展、包、主题 | TypeScript 运行时代码 | 不做（Swift 无法安全加载任意脚本；用 skill、模板和 ACP 替代） | 不做 |
| 对外接口 | print、JSON、RPC、SDK | `loom agent run`、`--json`、`loomd` 本机协议 | 已实现 |
| MCP | stdio 与 HTTP 客户端 | 未做 | 待做 |

## 7. 第三轮（2026-12-15）：pi 式上下文压缩

按 [pi compaction.md](https://github.com/earendil-works/pi/blob/2d39829e4ad0aaebe810b1fab7fe8aa6aa988058/packages/coding-agent/docs/compaction.md) 实现，代码在 [LoomCompaction.swift](../../../src/Core/LoomCore/Agents/LoomAgent/LoomCompaction.swift)。

| 项 | pi | Loom |
| --- | --- | --- |
| 触发 | 上下文 > 窗口 − 16384 | 同；窗口取服务商的 `contextWindow`（默认 128k，`--context-window` 或设置页填写），阈值不低于窗口一半 |
| 检查时机 | 工具结果追加后、下一次请求前；新提示前 | 每次模型请求前（含回合开头）。用上一次请求实际的输入 token 加之后新消息的估算（字符数 / 4） |
| 切点 | 从末尾累计到约 20k token，不切在工具结果上 | 同；保留量取 min(20k, 窗口 × 0.3)。超长的单个来回可切在助手消息上 |
| 摘要 | 固定小节：目标、约束与偏好、进度（完成 / 进行中 / 受阻）、关键决定、下一步、关键上下文；附读过与改过的文件 | 同格式；再次压缩时带上一份摘要做增量更新，文件清单跨压缩累积 |
| 序列化 | `[User]:`、`[Assistant]:`、`[Assistant tool calls]:`、`[Tool result]:`，工具结果截到 2000 字符，不带思考内容 | 同 |
| 超长恢复 | 服务商报上下文超长时压缩后重试一次 | 同：HTTP 400/413/422 且错误信息含 context length 等字样时压缩并重试一次，第二次报错 |
| 手动 | `/compact [重点]` | 同，在 Loom Agent 对话里发送；只压缩不调用模型，回答里给出摘要 |
| 存储 | 会话树里追加压缩条目，原条目保留 | 会话文件改为 `{summary, readFiles, modifiedFiles, compactions, messages}`，只留切点之后的消息；旧的数组格式照常读取。完整问答仍在 SQLite 的 `turns` 里 |

摘要失败时退回旧做法：省略最早的工具输出，并记一条 `runtime` 事件。

**验证**：`LoomAgentTests` 14 项，新增切点规则、会话文件升级与摘要位置、跨回合自动压缩加 `/compact`、超长后压缩重试与第二次报错。Magpie 实测（窗口设为 2 万）：读完 1200 行文件后上下文约 1.2 万 token，回合中途自动压缩，模型随后用 Grep 找到答案；两轮后不用工具仍答对第一轮的值。生成的摘要符合上述小节格式。

**未做**：pi 对分割回合分别生成两份摘要再合并（Loom 合成一份）；压缩请求关闭提示缓存写入；按服务商的 `/models` 自动读取上下文窗口。

## 8. 第四轮（2026-12-15）：回合中引导（steer）

即 [ADE 路线图](../2026-12-10/08:50-ade-roadmap.md) 阶段五 5.2，先在 Loom Agent 上实现；其他 Agent 暂不支持，客户端退回排队。

| 项 | 做法 |
| --- | --- |
| 语义（pi） | 运行中发出的消息在当前这批工具执行完、下一次模型请求前加入。模型准备结束时若有未处理的引导，再追加一步回应它（pi 的 catch-up poll）；决定结束的同时关闭引导，之后到达的消息被拒收，不会丢在中间 |
| 协议 | `run.steer {id, text, request}`，能力 `steer`，带幂等回执。回合已结束或不是 Loom Agent 时报错 |
| 运行时 | `RuntimeSession` 持有引导收件箱（每回合最多 32 条）；`AgentCall.steering` 由 Loom Agent 循环在工具批次后与结束前读取 |
| 记录 | 写入 `steer` 事件；回答正文在加入位置插入「> **引导**」引用块，因此历史、回放与导出都能看到 |
| App | 运行中的 Loom Agent 对话在输入框显示「引导」按钮（⇧⌘↩），⌘↩ 仍是排队。引导失败（回合刚结束）时自动改为排队，草稿不丢 |
| CLI | `loom run steer RUN 文本…`（也可 `--question` / `--stdin`） |

**验证**：`LoomAgentTests` 16 项，新增引导关闭时机、工具步骤后加入与回合结束后拒收。Magpie 实测：`loom agent run` 执行 `sleep 8` 时用 `loom run steer` 追加「main.py 有几行」，消息在该工具步骤后加入，模型再调一次 Bash，最终回答同时给出两件事的结果。

**未做**：Codex `turn/steer` 与 Claude Code 的回合中写入；pi 的「引导时跳过尚未开始的串行工具」。
