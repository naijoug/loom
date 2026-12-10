# OpenChamber

[openchamber/openchamber](https://github.com/openchamber/openchamber) @ [`aa45f5e`](https://github.com/openchamber/openchamber/tree/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087)（2026-12-10）· 13.7k ★ · TypeScript（React + Bun 服务；Electron、VS Code 扩展、移动端、PWA）· MIT

## 定位

建立在 OpenCode 服务之上的完整工作台：OpenCode 负责运行 Agent，OpenChamber 负责「决定尝试什么、让 Agent 不跑偏、评审结果、跨设备继续、发布」。功能密度高，文档完整，许多设计可直接用作 Loom 功能规格的参考。[README.md#L33-L70](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/README.md#L33-L70)

## 架构

- `packages/web`：服务端（`server/`，管理 OpenCode 进程、设置、会话上限）+ React 前端；`packages/ui` 共享组件；`electron`、`vscode`、`mobile` 为外壳；`sdk` 给外部调用。
- 终端基于 T3 Code 团队给 libghostty-vt 写的浏览器适配；diff 用 Pierre。
- 默认只监听 `127.0.0.1`；对外需 UI 密码、Passkey、按设备令牌，推荐 Private Relay（端到端加密、二维码配对、可撤销）。[security.mdx](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/security.mdx)

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| Session Goals | 把一条提示设为目标；每回合后用小模型审核「继续 / 完成 / 卡住」，自动发送继续提示；有 token 预算、续跑次数上限、出错即停；停止按钮永远优先 | 可借鉴，设计细致 |
| Multi-run | 同一提示发给最多 5 个模型，可各自独立 worktree；单个启动失败不影响其他 | 可借鉴 |
| Fusion | 合并多次运行中最好的部分到新会话 | 可借鉴（低优先级） |
| Changes Walkthrough | AI 把 diff 分组排序成「站点」，标注关键改动 / 背景，并列出决策、成本、限制、未测试等观察；与 Review 分开 | 可借鉴 |
| 权限三档 | Ask every time / Safety net（模型审核常规操作）/ Accept everything；只改变谁回答 ask，不解除 deny；会话中途可切换 | 已有（问我 / 自动审核 / 全部授权），语义对照可用 |
| Worktree 会话 | 新分支、已有分支、从 PR/issue 创建；Quick worktree 自动命名后重命名分支；自定义创建命令（写时复制工具） | 可借鉴 |
| 项目知识面板 | 项目级笔记、待办、计划；钉住的笔记加入当前会话上下文；待办可一键派给新会话 / worktree | 可借鉴 |
| GitHub 流程 | 从 issue/PR 开会话，回送失败检查与评审意见，更新或合并 PR | 可借鉴（低优先级） |
| 预览与元素拾取 | 应用预览，点选元素把截图、样式、位置、浏览器错误发给 Agent | 不适用于当前范围 |
| 跨设备继续 | Desktop、Web/PWA、VS Code、iOS、Android 打开同一会话，可重新连接运行中的终端 | 不适用（当前） |
| 跨项目状态总览 | 工作中 / 等待 / 完成 / 失败、待审批、定时任务、额度、token 与费用；会话文件夹 | 可借鉴 |
| 用量与额度 | 各 provider 当前窗口用量、按模型拆分、消耗速度；可选给 Agent 读取的用量工具 | 可借鉴 |
| 定时任务 | 一次、每日、每周、cron；可与 Goals 组合 | 可借鉴（低优先级） |
| 把会话移到另一台机器 | move-session-to-machine | 不适用 |
| 通知、主题、语音、技能目录、MCP | 常规配套 | 部分可借鉴（通知） |

## 值得参考的实现

- **Session Goals 文档**：目标必须自洽（审核者只看目标和最新回复）、安全上限、暂停语义。[session-goals.mdx](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/session-goals.mdx)
- **权限模式的语义**：三档只决定谁回答 ask，规则里的 deny 永远生效。Loom 文档可以用同样的方式说明三档。[permissions.mdx](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/permissions.mdx)
- **Walkthrough 与 Review 分开**：解释与评判分离，不给结论，只标关注点。[walkthrough.mdx](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/walkthrough.mdx)
- **自定义 worktree 创建命令**：通过 `$WORKTREE_PATH`、`$WORKTREE_BRANCH` 接入写时复制工具，减少依赖安装时间。[worktrees.mdx](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/worktrees.mdx)

## 不宜照搬

- 只支持 OpenCode 一个运行时；Loom 是多 Agent 适配。
- 功能面过广（主题、语音、Leads、Agent Pages 等）；优先取 Goals、Multi-run、Walkthrough、项目知识面板。
