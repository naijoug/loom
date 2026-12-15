# CloudCLI（Claude Code UI）

[siteboon/claudecodeui](https://github.com/siteboon/claudecodeui) @ [`92add90`](https://github.com/siteboon/claudecodeui/tree/92add9091948d9b1b91f7d6b781f83673ef20714)（2026-12-09）· 15.0k ★ · Node/TypeScript 服务端约 5.5 万行 + React 前端，另有 Electron 桌面壳 · AGPL-3.0（有商业云版本）

## 定位

自托管的 Web/移动端 Agent 工作台，也有桌面伴侣 App 和云托管版。支持 Claude Code、Codex、Cursor CLI、OpenCode，能自动发现本机已有的全部原生会话。

## 功能全景与技术架构

**浏览器或桌面 → 会话 REST 与实时 WebSocket → Provider 进程与原生历史**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 发现与登录 | 服务器扫描项目和各 Agent 的会话。用户在网页查找旧记录、固定常用会话，或从新草稿开始。网站账号和远端 CLI 的身份应分别配置。 | [项目说明](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/README.md) · [architecture](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/docs/architecture/README.md) |
| 发送与插话 | 首次发送需要把临时对话接到原生会话。实时增量显示文本、调用和审批，部分适配器能把新消息插进运行边界，侧问可另取结论而保留主线。 | [realtime-stream](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/docs/architecture/02-realtime-stream.md) · [conversation-handoff](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/docs/architecture/03-conversation-handoff.md) |
| 长历史 | 历史记录按需加载，实时区先显示尚未写回的增量，再和持久消息合并。上翻旧消息时需要保持当前位置，避免后台输出把用户拉到底部。 | [message-store-and-lazy-loading](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/docs/architecture/04-message-store-and-lazy-loading.md) · [scrolling](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/docs/architecture/05-scrolling.md) |
| 工具和交付 | 工具视图区分不同调用和结果。文件、Git、工作树、内嵌 Shell 与浏览器任务支持直接复查，分叉 Claude 会话时另生成能续聊的原生标识。 | [tool-view](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/docs/architecture/06-tool-view.md) · [项目说明](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/README.md) |
| 持续工作 | 后台任务与计划消息可在聊天之外查看。主机集中管理技能、MCP 和插件，移动端作为网页客户端使用同一服务。 | [项目说明](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/README.md) |

### 运行路径与状态归属

REST 建立会话并读取持久历史，WebSocket 网关把消息分配给运行注册表。适配器归一化各 Provider 的事件，注册表补序号和 ID 映射。客户端把历史数组与实时数组合成一条时间线，服务侧同步器维护会话索引。

**源码入口**　[Claude运行](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/modules/providers/list/claude/claude-runtime.provider.ts) · [Codex事件](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/modules/providers/list/codex/codex-runtime.provider.ts) · [会话索引](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/modules/database/repositories/sessions.db.ts) · [历史同步](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/modules/providers/services/session-synchronizer.service.ts) · [工作树界面](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/src/modules/git-panel/hooks/useWorktreesController.ts) · [浏览器任务](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/modules/browser-use/browser-use-runtime.ts) · [计划消息](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/src/modules/chat/composer/useScheduledMessages.ts)

## 从指定消息分叉 Claude 会话

选中一条消息作为分叉点时，新对话包含该条消息。用户可以尝试另一条解法，继续保留原对话。此处确认的是 Claude 记录的分叉，不涉及工作目录副本。

服务端把原生会话 ID、项目工作目录、可选截止消息和标题交给 Claude Agent SDK。SDK 负责重排消息 UUID 和父链。传入已编码的日志目录会导致二次编码。未收到新 ID 时适配器返回分叉失败。

**Loom 验收建议**　确认分叉后能关掉进程、从新 ID 续聊，并检查新旧分支的后续消息互不出现。界面单独标出两个对话是否共享文件。

文档与实现　[README.md](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/README.md) · [claude-fork.provider.ts L10](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/modules/providers/list/claude/claude-fork.provider.ts#L10) · [sessions.db.ts](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/modules/database/repositories/sessions.db.ts)

[检索该产品的文档](../sources.html#a12) · [官方入口](https://cloudcli.ai/docs) · [官网原始索引](https://cloudcli.ai/sitemap.xml) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | React Web，Electron 外壳 |
| U2 后台 | Node 服务 |
| U3 与本机 Agent 的通信 | Claude：官方 Agent SDK；Codex：app-server；OpenCode、Cursor 各有 runtime |
| U4 / U5 状态与审批 | 协议事件 |
| U6 客户端与后台 | WebSocket（chat、shell 两路） |
| U7 存储 | SQLite + 同步各 CLI 的原生会话文件 |

### 实现细节

- **按能力拆分的 Provider 接口**：每个 provider 由 runtime、sessions、synchronizer、models、auth、mcp、skills、fork 等「切面」组成，缺少某个切面即在 UI 隐藏对应功能（如不支持 fork 就不显示「分叉会话」）。[interfaces.ts](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/shared/interfaces.ts)
- **各 Agent 的接入方式**：Claude 用官方 `@anthropic-ai/claude-agent-sdk` 的 `query()`；Codex 用 app-server 客户端；OpenCode、Cursor 各有 runtime。[providers/list/](https://github.com/siteboon/claudecodeui/tree/92add9091948d9b1b91f7d6b781f83673ef20714/server/modules/providers/list)
- **会话同步器**：扫描各 CLI 的原生会话文件（如 `~/.claude` 的 JSONL）并写入 SQLite，支持单文件增量同步，配合文件监听。[interfaces.ts#L303](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/shared/interfaces.ts#L303-L312)
- WebSocket 分 chat 和 shell 两路；shell 是真实 PTY。

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ | — | — |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | — | — |
| B4 | 工具审批与权限档位 | ✓ | — | — |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ✓ | **模型目录**：内置精选模型与用户自定义模型合并 | 已有（模型选择） |
| B8 | 内置终端 | ✓ | **内置终端**：浏览器中的 PTY shell | 已有（原生终端页） |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A01 | **Worktree**（A01 Worktree 隔离） | 列出、创建、删除 worktree | A01：001、005、008、010、011、013、014、016、017、018 | 可借鉴 |
| A03、A02 | **Git 面板**（A03 提交、推送与 PR；A02 Diff 审阅与行评论回送） | status、diff、暂存、提交、AI 生成提交信息、分支、fetch/pull/push、撤销 | A03：001、005、008、011、013、016、017、018；A02：005、008、009、010、014、016、018 | 可借鉴：Loom 无 git 视图 |
| A06 | **回合中插话**（A06 回合中排队 / 引导） | 把用户消息投递进正在运行的回合，模型在下一个工具调用边界读取 | A06：001、005、008、018 | 可借鉴：Loom 已有下一轮排队，尚无回合中插话 |
| A07 | **会话分叉**（A07 分叉、编辑早先消息） | 把对话截到某条消息，生成新的原生 provider 会话 | A07：001、005、006、007、008、011、018 | 可借鉴 |
| A09 | **侧问（side question）**（A09 侧问） | 回合进行中另开一个分叉问一个问题，不打断主回合 | A09：018 | 可借鉴 |
| A13 | **运行通知**（A13 通知与注意力分级） | 桌面通知与 Webhook（回合结束、等待审批） | A13：004、005、006、008、011、013、019 | 已有：Loom 有系统通知；Webhook 无 |
| A15 | **认证状态**（A15 错误归类与运行诊断） | 每个 provider 报告登录状态 | A15：002、010、019 | 已有（`agent doctor`） |
| A16 | **后台任务列表**（A16 全局状态总览） | 列出回合结束后仍在运行的后台任务，可单独停止 | A16：002、004、011、013、018、019 | 可借鉴 |
| A17 | **原生会话自动发现**（A17 导入 / 发现原生 CLI 会话） | 同步 Claude、Codex、Cursor、OpenCode 本机已有会话，在 UI 中续聊 | A17：007、018、019 | 可借鉴：Loom 只显示在 Loom 中创建的会话 |
| A24 | **定时消息**（A24 定时任务与事件自动化） | 预约在某时刻向会话发送消息 | A24：001、002、003、004、008、009、010、011、013、014、015、018 | 可借鉴（低优先级） |
| A29 | **MCP / Skills 管理**（A29 MCP 与技能管理） | 读写各 CLI 的配置 | A29：002、003、007、010、013 | 不适用于当前范围 |
| A29 | **工具开关**（A29 MCP 与技能管理） | Claude 工具默认全部禁用，用户逐项开启 | A29：002、003、007、010、013 | 已有类似（权限档位） |
| A32 | **插件系统**（A32 插件 / 扩展） | 插件可加标签页和后端服务 | A32：003、008、015、017 | 不适用 |
| A33 | **Web 与移动端**（A33 远程、Web、手机访问） | 自托管 Web / 移动端，另有桌面伴侣 App 与云托管版 | A33：001、003、004、005、006、007、008、010、011、013、014、015、017 | 不适用（当前） |
| A36 | **浏览器任务**（A36 内置浏览器与预览） | 打开受控浏览器会话做调研或测试 | A36：003、004、005、008、010、011、013、015、018 | 不适用 |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 文件树与编辑 | 浏览、语法高亮、在线编辑 | 部分已有（Research 源码面板只读） |
| 语音输入 | 语音转文字发送 | 不适用 |

## 值得参考的实现

- **能力切面接口**：与 Loom 的 `agent doctor` 中 `sessionLifecycle`、`toolApproval` 能力字段思路一致，但粒度更细。新增能力（分叉、侧问、插话）时可按此扩展适配器协议，UI 根据能力显示入口。
- **回合中插话的约定**：「返回 false 时调用方改为普通新回合发送」，降级路径明确。[interfaces.ts](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/shared/interfaces.ts#L36-L90)
- **分叉返回新会话 ID 和文件路径**：先写数据库行，避免文件监听把新文件当成无关会话重复入库。

## 不宜照搬

- Web 服务默认暴露在网络上，需要另做认证；Loom 只用本机 Unix socket。
- 功能面很宽（TaskMaster、浏览器、插件、语音），维护成本高。
