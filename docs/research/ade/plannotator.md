# Plannotator

[backnotprop/plannotator](https://github.com/backnotprop/plannotator) @ [`c444a55`](https://github.com/backnotprop/plannotator/tree/c444a5527f2174fde3799b8e118544a9c5d6da78)（2026-12-10）· 17.1k ★ · TypeScript（Bun 服务 + React UI；VS Code 扩展、移动端）· 开源许可见仓库

> 按固定提交通过 GitHub API 读取 README、文件树和 hook 配置。

## 定位

不托管 Agent，而是做「人与 Agent 之间的评审层」：Agent 提交计划、文档、HTML、代码改动或消息时，在浏览器打开本地页面，人做批注、评论、建议代码，然后把反馈发回 Agent。支持 Claude Code、Codex、Copilot CLI、Gemini CLI、OpenCode、Pi、Droid、Amp 等。

## 架构

- `apps/hook`：Claude Code 插件。核心是 `PermissionRequest` hook 匹配 `ExitPlanMode`：Claude 退出计划模式时运行 `plannotator`，打开评审页并阻塞等待（timeout 345600 秒，即 4 天），批准或带批注的拒绝作为权限结果返回给 Claude。另有 `PreToolUse` 匹配 `EnterPlanMode`，以及压缩后在 `SessionStart` 打印 Inbox 未处理事项的提醒。[apps/hook/hooks/hooks.json](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/apps/hook/hooks/hooks.json)
- `packages/server`（本地服务）、`packages/ui` 与 `review-editor`（批注和 diff 评审）、`packages/inbox`（收件箱）、`packages/ai`（引导式评审）。
- 其他 Agent 通过各自插件接入；没有插件的 Agent 通过 MCP（`plannotator inbox mcp`）接入收件箱。

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 计划评审 | 拦截 `ExitPlanMode`，人批注后批准或退回 | 可借鉴：Loom 审批卡片可以专门渲染计划 |
| 文档 / 消息批注 | 对计划、规格、Agent 回复逐段评论后发回 | 可借鉴 |
| 代码评审 | 本地改动或远程 PR；行评论和建议代码发回 Agent；支持 Git、GitButler、jj、Perforce、GitHub、GitLab | 可借鉴 |
| 引导式评审 | Agent 把大 diff 按重要性分章节，每章概述配原始 diff | 可借鉴 |
| HTML 与本地站点批注 | 通过本地代理直接在运行中的页面上评论，热重载照常 | 不适用于当前范围 |
| Inbox | Agent 留下问题、文件、评审，不阻塞；人一次性回复，作为下一回合输入 | 可借鉴：非阻塞的「待处理」列表 |
| 压缩后提醒 | `SessionStart` (compact) 注入未结事项 | 可借鉴 |
| 终端版 | Herdr 插件、独立 TUI | 不适用 |

## 值得参考的实现

- **把计划审批做成富评审**：Claude 的 `ExitPlanMode` 本来就是一次权限请求，Loom 已有审批卡片，可以针对它显示 Markdown 计划并允许批注退回，而不只是允许 / 拒绝。
- **反馈格式**：批注被组织成结构化文本发回 Agent，作为拒绝理由或下一回合输入。
- **引导式评审的章节顺序**：核心改动、影响面、胶水代码。

## 不宜照搬

- 以插件形式装进用户的 Claude 配置；Loom 应在启动参数中通过 `--settings` 注入等价 hook。
- 阻塞 4 天的 hook 超时；Loom 的审批应当可以随停止操作取消。
