# CloudCLI（Claude Code UI）

[siteboon/claudecodeui](https://github.com/siteboon/claudecodeui) @ [`92add90`](https://github.com/siteboon/claudecodeui/tree/92add9091948d9b1b91f7d6b781f83673ef20714)（2026-12-09）· 15.0k ★ · Node/TypeScript 服务端约 5.5 万行 + React 前端，另有 Electron 桌面壳 · AGPL-3.0（有商业云版本）

## 定位

自托管的 Web/移动端 Agent 工作台，也有桌面伴侣 App 和云托管版。支持 Claude Code、Codex、Cursor CLI、OpenCode，能自动发现本机已有的全部原生会话。

## 架构

- **按能力拆分的 Provider 接口**：每个 provider 由 runtime、sessions、synchronizer、models、auth、mcp、skills、fork 等「切面」组成，缺少某个切面即在 UI 隐藏对应功能（如不支持 fork 就不显示「分叉会话」）。[interfaces.ts](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/shared/interfaces.ts)
- **各 Agent 的接入方式**：Claude 用官方 `@anthropic-ai/claude-agent-sdk` 的 `query()`；Codex 用 app-server 客户端；OpenCode、Cursor 各有 runtime。[providers/list/](https://github.com/siteboon/claudecodeui/tree/92add9091948d9b1b91f7d6b781f83673ef20714/server/modules/providers/list)
- **会话同步器**：扫描各 CLI 的原生会话文件（如 `~/.claude` 的 JSONL）并写入 SQLite，支持单文件增量同步，配合文件监听。[interfaces.ts#L303](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/shared/interfaces.ts#L303-L312)
- WebSocket 分 chat 和 shell 两路；shell 是真实 PTY。

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 原生会话自动发现 | 同步 Claude、Codex、Cursor、OpenCode 本机已有会话，在 UI 中续聊 | 可借鉴：Loom 只显示在 Loom 中创建的会话 |
| 会话分叉 | 把对话截到某条消息，生成新的原生 provider 会话 | 可借鉴 |
| 侧问（side question） | 回合进行中另开一个分叉问一个问题，不打断主回合 | 可借鉴 |
| 回合中插话 | 把用户消息投递进正在运行的回合，模型在下一个工具调用边界读取 | 可借鉴：Loom 当前需等回合结束或停止 |
| 后台任务列表 | 列出回合结束后仍在运行的后台任务，可单独停止 | 可借鉴 |
| 定时消息 | 预约在某时刻向会话发送消息 | 可借鉴（低优先级） |
| 运行通知 | 桌面通知与 Webhook（回合结束、等待审批） | 可借鉴：Loom 尚无系统通知 |
| Git 面板 | status、diff、暂存、提交、AI 生成提交信息、分支、fetch/pull/push、撤销 | 可借鉴：Loom 无 git 视图 |
| Worktree | 列出、创建、删除 worktree | 可借鉴 |
| 文件树与编辑 | 浏览、语法高亮、在线编辑 | 部分已有（Research 源码面板只读） |
| 内置终端 | 浏览器中的 PTY shell | 已有（原生终端页） |
| 浏览器任务 | 打开受控浏览器会话做调研或测试 | 不适用 |
| 模型目录 | 内置精选模型与用户自定义模型合并 | 已有（模型选择） |
| 认证状态 | 每个 provider 报告登录状态 | 已有（`agent doctor`） |
| MCP / Skills 管理 | 读写各 CLI 的配置 | 不适用于当前范围 |
| 工具开关 | Claude 工具默认全部禁用，用户逐项开启 | 已有类似（权限档位） |
| 语音输入 | 语音转文字发送 | 不适用 |
| 插件系统 | 插件可加标签页和后端服务 | 不适用 |

## 值得参考的实现

- **能力切面接口**：与 Loom 的 `agent doctor` 中 `sessionLifecycle`、`toolApproval` 能力字段思路一致，但粒度更细。新增能力（分叉、侧问、插话）时可按此扩展适配器协议，UI 根据能力显示入口。
- **回合中插话的约定**：「返回 false 时调用方改为普通新回合发送」，降级路径明确。[interfaces.ts](https://github.com/siteboon/claudecodeui/blob/92add9091948d9b1b91f7d6b781f83673ef20714/server/shared/interfaces.ts#L36-L90)
- **分叉返回新会话 ID 和文件路径**：先写数据库行，避免文件监听把新文件当成无关会话重复入库。

## 不宜照搬

- Web 服务默认暴露在网络上，需要另做认证；Loom 只用本机 Unix socket。
- 功能面很宽（TaskMaster、浏览器、插件、语音），维护成本高。
