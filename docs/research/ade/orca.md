# Orca

把本机和远端的编码 Agent、项目、分支、终端和评审放入同一工作台。

[固定版本 03ecbd9](https://github.com/stablyai/orca/tree/03ecbd9590d97e01766e6cc96fb346c812644f6e) · [使用说明](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/README.md) · [全部产品](../README.md)

## 功能全景与技术架构

**项目与主机 → 独立工作区 → Native Chat 或终端 → 评审与自动化**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 项目边界 | 多仓项目能组合仓库和普通目录，工作区覆盖这些成员。以工作树分隔不同实现，创建时可同时指定要启动的 Agent。 | [multi-repo-projects](https://orca.dev/docs/model/multi-repo-projects) · [worktrees](https://orca.dev/docs/model/worktrees) |
| Agent 入口 | 结构化 Chat 显示工具事件、确认和原生历史，终端保留命令行交互。工具发现、账号切换、用量和模型能力由主机侧判断，不能把桌面安装映射给所有远端。 | [native-chat](https://orca.dev/docs/agents/native-chat) · [项目说明](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/README.md) |
| 验证 | 文件预览、拖入附件、设计模式、浏览器与模拟器帮助检查产物。可把结果和 Git 差异、GitHub 或 Linear 事项联系起来，再提交和审阅。 | [项目说明](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/README.md) |
| 恢复与远端 | 窗口重开恢复工作树、分屏、滚动缓冲和焦点。独立 PTY daemon 管进程，SSH 管远程主机。恢复旧画面时仍需判断会话进程是否存活。 | [session-restore](https://orca.dev/docs/model/session-restore) |
| 自动化 | 调度提示可针对新建的工作树或已有工作区，选择新会话或复用。Bot 还可使用事件触发和可编辑的 Markdown 记忆。取消运行记录与停止 Agent 的语义需要分别看命令。 | [automations](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/skill-guides/orca-cli/references/automations.md) · [项目说明](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/README.md) |

### 运行路径与状态归属

主进程负责预检、工作树启动与 SSH，PTY 恢复路径和结构化协议连接分离。Codex 走 app-server 中继，OpenCode 有独立 ACP 连接。云端服务、移动控制和本机工作区属于不同可用性边界。

**源码入口**　[安装检测](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/preflight/installed-agent-detection.ts) · [工作树启动](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/agent-launch/startup-agent-worktree-create.ts) · [SSH连接](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/ssh/connection/ssh-connection-manager.ts) · [PTY恢复](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/daemon/providers/adapter/daemon-pty-daemon-recovery.ts) · [Codex中继](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/codex/app-server/codex-app-server-relay.ts) · [OpenCode适配](https://github.com/stablyai/orca/blob/03ecbd9590d97e01766e6cc96fb346c812644f6e/src/main/opencode/acp/opencode-acp-connection.ts)

[按主题查阅资料](../sources.html#x02) · [本机发现专题](../local-agent-discovery.md)

## Orca 如何在目标主机确认 Agent 可用

用户在终端已经装好 CLI，桌面应用可能拿不到相同环境。Orca 允许覆盖命令，在目标主机合并探测正常命令与覆盖路径，还能识别宿主管理的安装。

检测入口可以先补齐 shell PATH。探测列表经过去重，覆盖命令还需满足依赖集合。宿主管理的副本只在本机上下文合并，避免把它误报为 WSL 客体里的可执行工具。

**Loom 验收建议**　同一工具在桌面可用、远端未安装时，分别显示各自结果。发现成功后继续分开验证协议、登录和模型可用性。
