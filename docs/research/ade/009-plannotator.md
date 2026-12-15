# Plannotator

[backnotprop/plannotator](https://github.com/backnotprop/plannotator) @ [`c444a55`](https://github.com/backnotprop/plannotator/tree/c444a5527f2174fde3799b8e118544a9c5d6da78)（2026-12-10）· 17.1k ★ · TypeScript（Bun 服务 + React UI；VS Code 扩展、移动端）· 开源许可见仓库

> **初查记录（2026-12-10）**　按固定提交通过 GitHub API 读取 README、文件树和 hook 配置。

## 定位

不托管 Agent，而是做「人与 Agent 之间的评审层」：Agent 提交计划、文档、HTML、代码改动或消息时，在浏览器打开本地页面，人做批注、评论、建议代码，然后把反馈发回 Agent。支持 Claude Code、Codex、Copilot CLI、Gemini CLI、OpenCode、Pi、Droid、Amp 等。

## 功能全景与技术架构

**Agent 集成入口 → 评审服务与浏览器 → 批注和决定 → 原会话或 Inbox**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 计划审阅 | 在计划工具即将退出或经显式命令打开评审。用户圈选内容、提修改、同意或关闭。Agent 端需要把决定和意见一起读取，单纯关窗不能推导为同意。 | [项目说明](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/README.md) · [inbox-plan-card](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/docs/agent-guides/inbox-plan-card.md) |
| 内容批注 | 可选 Markdown、HTML、网址或文件夹。正文选择用于文字反馈，网页元素用于定位视觉问题。导出时维持原位置、回复链与文件身份，供原 Agent 继续。 | [annotate](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/docs/agent-guides/annotate.md) |
| 代码与引导评审 | 在本机改动或 PR 中逐段批注，结合说明和测试路径检查关键变更。自定义 review 可以用技能定义评审方式，意见仍通过评审输出交还。 | [项目说明](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/README.md) · [custom-reviews](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/docs/custom-reviews.md) |
| 收件箱 | 常驻服务汇集来自不同 Agent 的消息、问题、计划卡和文件。问题可单独答复，计划卡保留评审操作，跨机器查看仍需知道原始工作发生在哪台机器。 | [inbox-foundation](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/docs/agent-guides/inbox-foundation.md) · [inbox-plan-card](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/docs/agent-guides/inbox-plan-card.md) |
| 例行任务 | 保存提示、目录、Agent 和周期后在创建它的机器运行，每次结果进入同一收件箱线程。连接的其他机器可以管理计划和查看执行历史。 | [inbox-routines](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/docs/agent-guides/inbox-routines.md) |

### 运行路径与状态归属

Hook 命令负责从宿主输入解析计划和生成结果。共享核心解析批注的父子关系，文件存储保留计划、批注及版本。临时评审入口与机器级 Inbox 服务生命周期不同，后者另管定时规则、线程和通知。

**源码入口**　[计划解析](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/apps/hook/server/claude-plan.ts) · [内容批注](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/apps/hook/server/annotate-command.ts) · [评审输出](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/apps/hook/server/review-output.ts) · [回复关系](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/packages/core/annotation-threads.ts) · [文件存储](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/packages/shared/storage.ts) · [收件箱协调](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/packages/server/inbox-coordinator-watch.ts) · [例行任务](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/packages/server/inbox-scheduled.ts)

## 一次评审最终交还什么

用户可以在代码行、PR 描述或已有评论上提意见。即使没有任何行内标注，纯文字也可能要求修改。评审结果区分通过、留下意见和关闭，关闭窗口不能默认算通过。

输出层同时接收反馈正文与标注列表。回复通过 `inReplyTo` 关联，导出、面板和外部导入共用建树规则。父项缺失、自引用或环中成员会成为根，保证异常引用不会让意见消失。

**Loom 验收建议**　分别测试纯文字退回、只有行批注、用户取消、父评论失效。交还给 Agent 前预览实际文本，切换 diff 后保留失去锚点的意见。

文档与实现　[README.md](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/README.md) · [review-output.ts L17](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/apps/hook/server/review-output.ts#L17) · [storage.ts L60](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/packages/shared/storage.ts#L60) · [annotation-threads.ts L2](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/packages/core/annotation-threads.ts#L2)

[检索该产品的文档](../sources.html#a09) · [官方入口](https://plannotator.ai/docs) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | 浏览器页面、VS Code 扩展 |
| U2 后台 | Bun 本机服务（按需启动） |
| U3 与本机 Agent 的通信 | 不托管 Agent，通过各 Agent 的插件、hooks 介入 |
| U4 / U5 状态与审批 | `PermissionRequest` hook 拦截 `ExitPlanMode`，阻塞等待评审结果 |
| U6 客户端与后台 | 本机 HTTP |
| U7 存储 | 计划、批注及版本用 Markdown，版本旁保存 Agent 元数据 JSON |

### 实现细节

- `apps/hook`：Claude Code 插件。核心是 `PermissionRequest` hook 匹配 `ExitPlanMode`：Claude 退出计划模式时运行 `plannotator`，打开评审页并阻塞等待（timeout 345600 秒，即 4 天），批准或带批注的拒绝作为权限结果返回给 Claude。另有 `PreToolUse` 匹配 `EnterPlanMode`，以及压缩后在 `SessionStart` 打印 Inbox 未处理事项的提醒。[apps/hook/hooks/hooks.json](https://github.com/backnotprop/plannotator/blob/c444a5527f2174fde3799b8e118544a9c5d6da78/apps/hook/hooks/hooks.json)
- `packages/server`（本地服务）、`packages/ui` 与 `review-editor`（批注和 diff 评审）、`packages/inbox`（收件箱）、`packages/ai`（引导式评审）。
- 其他 Agent 通过各自插件接入；没有插件的 Agent 通过 MCP（`plannotator inbox mcp`）接入收件箱。

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | — 评审层 | — | — |
| B2 | 会话管理 | — | — | — |
| B3 | 结构化消息流 | — | — | — |
| B4 | 工具审批与权限档位 | 部分（计划） | — | — |
| B5 | 多会话并行 | — | — | — |
| B6 | 项目 / 工作区 | — | — | — |
| B7 | 模型选择 | — | — | — |
| B8 | 内置终端 | — | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A24 | **事件与计划任务** | Inbox Routines 按计划启动 Agent 并把结果送入原线程 | A24：001、002、003、004、008、010、011、012、013、014、015、018 | 参考 |
| A02 | **代码评审**（A02 Diff 审阅与行评论回送） | 本地改动或远程 PR；行评论和建议代码发回 Agent；支持 Git、GitButler、jj、Perforce、GitHub、GitLab | A02：005、008、010、012、014、016、018 | 可借鉴 |
| A05 | **引导式评审**（A05 AI 辅助评审） | Agent 把大 diff 按重要性分章节，每章概述配原始 diff | A05：002、011、013、017 | 可借鉴 |
| A10 | **计划评审**（A10 计划评审） | 拦截 `ExitPlanMode`，人批注后批准或退回 | A10：005 | 可借鉴：Loom 审批卡片可以专门渲染计划 |
| A10 | **文档 / 消息批注**（A10 计划评审） | 对计划、规格、Agent 回复逐段评论后发回 | A10：005 | 可借鉴 |
| A28 | **Inbox**（A28 把 App 能力开放给外部 Agent） | Agent 留下问题、文件、评审，不阻塞；人一次性回复，作为下一回合输入 | A28：001、004、005、008、011 | 可借鉴：非阻塞的「待处理」列表 |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| HTML 与本地站点批注 | 通过本地代理直接在运行中的页面上评论，热重载照常 | 不适用于当前范围 |
| 压缩后提醒 | `SessionStart` (compact) 注入未结事项 | 可借鉴 |
| 终端版 | Herdr 插件、独立 TUI | 不适用 |

## 值得参考的实现

- **把计划审批做成富评审**：Claude 的 `ExitPlanMode` 本来就是一次权限请求，Loom 已有审批卡片，可以针对它显示 Markdown 计划并允许批注退回，而不只是允许 / 拒绝。
- **反馈格式**：批注被组织成结构化文本发回 Agent，作为拒绝理由或下一回合输入。
- **引导式评审的章节顺序**：核心改动、影响面、胶水代码。

## 不宜照搬

- 以插件形式装进用户的 Claude 配置；Loom 应在启动参数中通过 `--settings` 注入等价 hook。
- 阻塞 4 天的 hook 超时；Loom 的审批应当可以随停止操作取消。
