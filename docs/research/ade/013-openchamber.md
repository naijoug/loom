# OpenChamber

[openchamber/openchamber](https://github.com/openchamber/openchamber) @ [`aa45f5e`](https://github.com/openchamber/openchamber/tree/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087)（2026-12-10）· 13.7k ★ · TypeScript（React + Bun 服务；Electron、VS Code 扩展、移动端、PWA）· MIT

## 定位

建立在 OpenCode 服务之上的完整工作台：OpenCode 负责运行 Agent，OpenChamber 负责「决定尝试什么、让 Agent 不跑偏、评审结果、跨设备继续、发布」。功能密度高，文档完整，许多设计可直接用作 Loom 功能规格的参考。[README.md#L33-L70](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/README.md#L33-L70)

## 功能全景与技术架构

**OpenCode 服务 → 多端工作区 → 并行会话组 → 比较与综合**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 工作入口 | 侧栏聚合跨项目的进行中会话，收到完成或待输入通知后回到对应项目。需要独立分支时由工作树会话持有专门目录。 | [sessions-in-work](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/sessions-in-work.mdx) · [notifications](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/notifications.mdx) · [worktrees](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/worktrees.mdx) |
| 并行比较 | 在模型选择器或命令面板创建 Multi-run，设置项目、名称、统一提示和多个模型。每个模型有独立会话，是否隔离文件另外选择。 | [multi-run](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/multi-run.mdx) |
| 综合结果 | 比较各会话输出后再用 Fusion 读取可用候选和不同版本的提示。没有可用输出时有单独的失败路径，综合回答并不会自动合并多条 Git 分支。 | [multi-run](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/multi-run.mdx) |
| 权限 | Ask、Safety net 和全部接受决定如何处理需要询问的规则，明确拒绝仍然有效。Safety net 超时或需要人判断时停在卡片，草稿与已有会话分别保存。 | [permissions](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/permissions.mdx) |
| 交付与自动化 | 用改动导览、Git 操作和预览检查结果。多步 Workflow 可跨重启等待用户答复。工具默认关闭，外部本地服务需配置插件，远程 OpenCode 服务与 VS Code 扩展不提供这一功能。 | [workflows](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/workflows.mdx) · [worktrees](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/worktrees.mdx) |

### 运行路径与状态归属

OpenCode 持有模型和工具执行。宿主界面的权限存储、并行组状态与综合输入装配分工明确。Web 服务另提供 Git 路由，工作流运行视图处理流程进度。更换设备时既需要会话身份也需要能访问原工作区。

**源码入口**　[Git路由](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/web/server/lib/git/routes.ts) · [工作流视图](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/ui/src/components/chat/workflows/WorkflowRunView.tsx) · [权限状态](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/ui/src/stores/permissionStore.ts) · [并行会话组](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/ui/src/stores/useMultiRunStore.ts) · [综合输入](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/ui/src/lib/multirun/fusion.ts)

## 草稿权限与运行中会话权限

用户在输入框切换权限档位时，界面要先知道是在准备新会话还是修改现有会话。如果两者都没有，操作会引导用户先打开会话。

切换函数用当前模式、安全能力和可选模式集合计算下一档。新草稿只更新草稿状态，已有会话则按权限所属会话 ID 异步提交并处理失败。锁定模式还有单独的点击路径。

**Loom 验收建议**　先在新建页改变档位，再切回已有线程，验证不会串改。切换请求失败时显示上一次确认的有效档位，并允许重试。

文档与实现　[permissions.mdx](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/permissions.mdx) · [permissionAutoAccept.ts L46](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/ui/src/components/chat/permissionAutoAccept.ts#L46)

[检索该产品的文档](../sources.html#a13) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | React；Electron、VS Code、PWA、手机 |
| U2 后台 | Bun 服务管理 OpenCode 进程 |
| U3 与本机 Agent 的通信 | 只用 OpenCode，经 OpenCode 服务的 API |
| U4 / U5 状态与审批 | OpenCode 事件与权限请求 |
| U6 客户端与后台 | 本机 HTTP，默认只监听 127.0.0.1 |
| U7 存储 | OpenCode 自身 |

### 实现细节

- `packages/web`：服务端（`server/`，管理 OpenCode 进程、设置、会话上限）+ React 前端；`packages/ui` 共享组件；`electron`、`vscode`、`mobile` 为外壳；`sdk` 给外部调用。
- 终端基于 T3 Code 团队给 libghostty-vt 写的浏览器适配；diff 用 Pierre。
- 默认只监听 `127.0.0.1`；对外需 UI 密码、Passkey、按设备令牌，推荐 Private Relay（端到端加密、二维码配对、可撤销）。[security.mdx](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/security.mdx)

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✗ 仅 OpenCode | — | — |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | — | — |
| B4 | 工具审批与权限档位 | ✓ 三档 | **权限三档**：Ask every time / Safety net（模型审核常规操作）/ Accept everything；只改变谁回答 ask，不解除 deny；会话中途可切换（另见 A12） | 已有（问我 / 自动审核 / 全部授权），语义对照可用 |
| B5 | 多会话并行 | ✓ | — | — |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ✓ | — | — |
| B8 | 内置终端 | ✓ | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A25 | **多阶段工作流** | 脚本运行多个 Agent 并暂停提问，[持久保存运行](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/web/server/lib/workflows/store.ts)。默认关闭 | A25：001、002、003、004、010、011、014、015 | 参考 |
| A01 | **Worktree 会话**（A01 Worktree 隔离） | 新分支、已有分支、从 PR/issue 创建；Quick worktree 自动命名后重命名分支；自定义创建命令（写时复制工具） | A01：001、005、008、010、011、012、014、016、017、018 | 可借鉴 |
| A03、A04 | **GitHub 流程**（A03 提交、推送与 PR；A04 CI 与评审意见回送 Agent） | 从 issue/PR 开会话，回送失败检查与评审意见，更新或合并 PR | A03：001、005、008、011、012、016、017、018；A04：011 | 可借鉴（低优先级） |
| A05 | **Changes Walkthrough**（A05 AI 辅助评审） | AI 把 diff 分组排序成「站点」，标注关键改动 / 背景，并列出决策、成本、限制、未测试等观察；与 Review 分开 | A05：002、009、011、017 | 可借鉴 |
| A12 | **权限三档**（A12 模型自动审核档） | 见上方基础功能 B4 | A12：001 | 已有（问我 / 自动审核 / 全部授权），语义对照可用 |
| A13、A29 | **通知、主题、语音、技能目录、MCP**（A13 通知与注意力分级；A29 MCP 与技能管理） | 常规配套 | A13：004、005、006、008、011、012、019；A29：002、003、007、010、012 | 部分可借鉴（通知） |
| A14 | **用量与额度**（A14 用量与额度） | 各 provider 当前窗口用量、按模型拆分、消耗速度；可选给 Agent 读取的用量工具 | A14：001、002、007、010、014、015、017、019 | 可借鉴 |
| A16 | **跨项目状态总览**（A16 全局状态总览） | 工作中 / 等待 / 完成 / 失败、待审批、定时任务、额度、token 与费用；会话文件夹 | A16：002、004、011、012、018、019 | 可借鉴 |
| A19 | **项目知识面板**（A19 项目知识与规格） | 项目级笔记、待办、计划；钉住的笔记加入当前会话上下文；待办可一键派给新会话 / worktree | A19：007、014、017 | 可借鉴 |
| A23 | **Session Goals**（A23 会话目标与自动继续） | 把一条提示设为目标；每回合后用小模型审核「继续 / 完成 / 卡住」，自动发送继续提示；有 token 预算、续跑次数上限、出错即停；停止按钮永远优先 | A23：006 | 可借鉴，设计细致 |
| A24 | **定时任务**（A24 定时任务与事件自动化） | 一次、每日、每周、cron；可与 Goals 组合 | A24：001、002、003、004、008、009、010、011、012、014、015、018 | 可借鉴（低优先级） |
| A27 | **Multi-run**（A27 多模型并跑） | 同一提示发给最多 5 个模型，可各自独立 worktree；单个启动失败不影响其他 | A27：仅本产品 | 可借鉴 |
| A27 | **Fusion**（A27 多模型并跑） | 合并多次运行中最好的部分到新会话 | A27：仅本产品 | 可借鉴（低优先级） |
| A33 | **跨设备继续**（A33 远程、Web、手机访问） | Desktop、Web/PWA、VS Code、iOS、Android 打开同一会话，可重新连接运行中的终端 | A33：001、003、004、005、006、007、008、010、011、012、014、015、017 | 不适用（当前） |
| A33 | **把会话移到另一台机器**（A33 远程、Web、手机访问） | move-session-to-machine | A33：001、003、004、005、006、007、008、010、011、012、014、015、017 | 不适用 |
| A36 | **预览与元素拾取**（A36 内置浏览器与预览） | 应用预览，点选元素把截图、样式、位置、浏览器错误发给 Agent | A36：003、004、005、008、010、011、012、015、018 | 不适用于当前范围 |

## 值得参考的实现

- **Session Goals 文档**：目标必须自洽（审核者只看目标和最新回复）、安全上限、暂停语义。[session-goals.mdx](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/session-goals.mdx)
- **权限模式的语义**：三档只决定谁回答 ask，规则里的 deny 永远生效。Loom 文档可以用同样的方式说明三档。[permissions.mdx](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/permissions.mdx)
- **Walkthrough 与 Review 分开**：解释与评判分离，不给结论，只标关注点。[walkthrough.mdx](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/walkthrough.mdx)
- **自定义 worktree 创建命令**：通过 `$WORKTREE_PATH`、`$WORKTREE_BRANCH` 接入写时复制工具，减少依赖安装时间。[worktrees.mdx](https://github.com/openchamber/openchamber/blob/aa45f5e7b1a1c4f6caa1c581e027b3f7250bf087/packages/docs/content/docs/worktrees.mdx)

## 不宜照搬

- 只支持 OpenCode 一个运行时；Loom 是多 Agent 适配。
- 功能面过广（主题、语音、Leads、Agent Pages 等）；优先取 Goals、Multi-run、Walkthrough、项目知识面板。
