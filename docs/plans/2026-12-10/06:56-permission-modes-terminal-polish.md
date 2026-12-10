# 三档权限、终端启动页与运行动画

2026-12-10 · 已提交 `c2536df`。承接 [05:45 输入框选择器](05:45-composer-pickers.md)。

## 1. 问题

用户反馈（附 Claude Code、OpenCode 模型面板、Codex 终端运行中、OpenCode 新建终端页四张截图）：

1. 聊天输入框的权限只有「只读 / 可编辑」，不实用。权限应是一个三档选择：Agent 遇到需要审批的操作时，**问我（Ask）**、**自动审核（Auto）**，还是**全部授权（Full）**。不需要其他档位。
2. 新建终端页面不好看，需要重新设计。
3. 运行中的动画需要美化。

## 2. 两个 CLI 的支持情况（本机实测）

| 档位 | Codex（`codex app-server` 的 `thread/start` / `thread/resume`） | Claude Code（`claude -p`） |
| --- | --- | --- |
| Ask | `approvalPolicy: on-request`、`sandbox: workspace-write`、`approvalsReviewer: user`；响应 `workspaceWrite` / `user` | `--permission-mode manual`，审批走 `--permission-prompt-tool stdio`（现有「可编辑」路径） |
| Auto | 同上，`approvalsReviewer: auto_review`；响应 `workspaceWrite` / `auto_review` | `--permission-mode auto`（`--restricted` 下可用） |
| Full | `approvalPolicy: never`、`sandbox: danger-full-access`；响应 `dangerFullAccess` | `--permission-mode bypassPermissions`。实测 `--restricted` 下报错「bypassPermissions not supported in restricted mode」，因此 Full 去掉 `--restricted`，仍用 `--tools` 限定工具清单 |

验证方式：Codex 用脚本驱动 app-server 发 `initialize` 与三种 `thread/start`（不发 turn，不调用模型）；Claude 用空输入启动三种参数组合，只校验参数解析（`bogus` 会报允许值列表）。真实回合（Auto 的账号资格、Full 首次确认）未在本机验证，见第 6 节。

其他 Agent：

- OpenCode 无自动审核者：支持 Ask（编辑逐项询问，沿用现有规则）与 Full（读、搜索、编辑、shell、webfetch、websearch 全部允许，`.env` 读取仍拒绝）。
- 通用 ACP 启动器：Ask 使用 Agent 自身的审批请求；Full 由 Loom 对 Agent 发来的审批请求自动允许并记一条 runtime 事件。不支持 Auto。
- 不支持 Auto 的 Agent 在面板中该行置灰并说明原因；当前档位不受支持时发送按 Ask 处理。

## 3. 数据与协议

- LoomCore 新增 `AccessMode`：`read`（Research 与诊断内部使用，不出现在 Chat 面板）、`ask`、`auto`、`full`。
- `Store.send` 增加 `access:` 参数，保留 `allowWrite:`（`true` 视为 `ask`），旧调用方与测试不变。
- daemon 协议 `run.start` 增加 `access` 字段，同时继续发送 `write`。旧客户端只发 `write=1` 时按 `ask` 处理。
- 原生会话绑定：`read`、`ask` 的身份值与前缀保持 `read` / `write`，已有会话可继续原生续接；`auto`、`full` 使用新值，切换档位会重建上下文。
- CLI：`loom chat send` 新增 `--access ask|auto|full`，`--allow-write` 等同 `--access ask`。

## 4. 界面

- 权限面板三行：问我 · 逐项审批、自动审核、全部授权。每行说明遇到审批时谁来决定；Full 用警示色并说明风险。
- 默认 Ask。档位在应用内保持，不再每条消息后恢复；Ask、Auto 记入 UserDefaults，Full 不持久化，重启后回到 Ask。
- 去掉每条消息的「确认发送」提示条：Ask 本身逐项审批，Full 在选择时已有警示。UI 测试删除 `turn-confirm` 步骤，标识改为 `access-mode-ask|auto|full`。
- 新建终端页重新排版：顶部为当前 Agent 色调的头图卡（大图标、标题、托管说明），Agent 改为横向分段卡片，工作目录列表加搜索与选中高亮，选项与操作区合并到底部操作栏。
- 运行动画：新增共享 `RunningIndicator`（Agent 色调的三点波浪）与 `PulseDot`（呼吸光圈），替换聊天「正在思考」、回合状态徽标、侧栏会话、终端标签中的系统转圈。思考提示附加已运行秒数。

## 5. 验证

`swift test`、`swift build`、`scripts/debug.sh build`、Xcode UI 测试；截图放 `.designs/permission-modes/`；重新安装到 `/Applications`。

## 6. 未验证项

- Claude Code `auto` 是否对当前账号与模型可用，`bypassPermissions` 在 `-p` 下是否需要首次确认：需真实回合，未在本机发送。
- Codex `auto_review` 的审核结果展示：需真实回合触发审批。

## 7. 实施记录

- `Sources/LoomCore/AccessMode.swift`：新增 `AccessMode` 与 `Agent.supports(_:)`。`Store.send`、`DaemonClient.start/send` 增加 `access:`，保留 `allowWrite:`。daemon `run.start` 读 `access`，缺省回退 `write`。
- `Adapters.swift`：Codex `thread/start|resume` 按档位发 `approvalPolicy`、`approvalsReviewer`、`sandbox`，并校验响应；Claude `arguments(access:)` 按档位选 `--permission-mode`，Full 去掉 `--restricted`；Full 档下 Agent 仍发来的审批请求由 Loom 自动允许并记 `runtime` 事件。
- `OpenCode.swift`：规则按档位生成，Full 增加 shell、webfetch、websearch。
- CLI：`--access ask|auto|full`。README 第 54、60、78 行的权限说明按新档位改写。
- 界面：`AccessChoice` 三行面板（`turn-access`、`access-mode-*`），删除确认条；`App/Motion.swift` 新增 `RunningDots`、`PulseDot`、`ShimmerText`，用于思考提示、回合状态、侧栏、终端标签与状态胶囊；`TerminalPage` 启动页重排（头图卡与终端预览、Agent 网格、目录搜索与两行条目、Claude 才显示状态钩子、底部「将运行」操作栏）。
- 测试：新增 `AccessModeTests`（协议回退、Agent 支持、Claude 参数）；UI 测试改用新标识。`swift test` 25 项（1 跳过）通过；UI 测试 10 项中 8 通过、2 项可选跳过；`scripts/debug.sh build` 与 Release 构建通过。
- 安装：Release 构建已装到 `/Applications/Loom.app`（经用户同意结束了旧版的 3 个终端会话）。截图 `.designs/permission-modes/01–04`：权限面板、终端启动页（Codex / Claude Code）、空白对话页。首次安装后发现头图卡的终端预览被 `ViewThatFits` 隐藏、空白页仍写「默认只读」，已修正并重新安装。
- 运行动画（思考提示、终端标签呼吸点）需要真实回合或正在工作的终端才会出现，本次未截图。
