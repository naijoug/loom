# Paseo

多个客户端连接同一个运行主机，用户可以切换设备、并行开发和检查结果。

[固定版本 d59e2bd](https://github.com/getpaseo/paseo/tree/d59e2bd17c400c0cd46ef7ceab3126631ead37cb) · [使用说明](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/README.md) · [全部产品](../README.md)

## 功能全景与技术架构

**桌面、手机、Web 或 SDK → daemon → Agent 与工作树 → 终端和交付物**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 环境与配置档 | 用具名 profile 组合 Provider、模型、模式、思考级别与系统提示。给调度者的附注帮助判断适合哪种任务，最终选择仍受目标机器配置限制。 | [agent-profiles](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/public-docs/agent-profiles.md) |
| 并行工作 | 从相同基线创建多个独立工作树，分别分派 Agent。用 `.worktreeinclude` 声明需复制的本地配置，避免每个新目录都要手工准备环境。 | [parallel-development](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/public-docs/parallel-development.md) · [worktreeinclude](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/public-docs/worktrees/worktreeinclude.md) |
| 检查和接管 | 在工作区内一起查看文件、diff、终端和浏览器。可在两条分支各跑一份应用，再从另一设备查看、继续输入或语音沟通。 | [parallel-development](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/public-docs/parallel-development.md) · [项目说明](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/README.md) |
| 插件 | 服务器插件能注册生命周期 Hook，启用后即使没有前端页面也可接收相应事件。UI 作为观察入口，持续工作依赖后台服务。 | [hooks](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/public-docs/plugins/hooks.md) |
| 自动化与集成 | Hub 提供管理触发、手动运行与 daemon 的 API。TypeScript 客户端让程序选择目标并驱动 daemon。脚本发出请求后仍需等待执行状态。 | [api](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/public-docs/hub/api.md) · [sdk](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/public-docs/sdk/index.md) |

### 运行路径与状态归属

ProviderRegistry 描述各后端能力，AgentManager 管理会话，工作树模块处理分支环境，终端模块单独按修订号分块回放。跨设备路径另有安全通道，终端恢复与 Agent 状态恢复需要分别确认。

**源码入口**　[能力注册](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/server/agent/provider-registry.ts) · [终端回放](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/terminal/terminal-replay.ts) · [会话进程](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/server/agent/agent-manager.ts) · [工作树管理](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/server/src/utils/worktree.ts) · [安全通道](https://github.com/getpaseo/paseo/blob/d59e2bd17c400c0cd46ef7ceab3126631ead37cb/packages/relay/src/secure-channel.ts)

[按主题查阅资料](../sources.html#x03) · [本机发现专题](../local-agent-discovery.md)

## Paseo 如何把同一个终端搬到另一块屏幕

用户从另一台设备打开工作区时，既需要 Agent 的结构化会话，也需要终端当前画面。Provider 注册表分别接入 Claude、Codex app-server、通用 ACP 与 OpenCode 等实现。

终端回放单独使用 begin、data、end 三段。开始帧带行列数、保留历史行数、修订号及前导数据，正文按 64 KiB 分块。客户端据此可以先恢复终端尺寸，再绘制内容。终端字节流本身不能代替可回答的审批事件。

**Loom 验收建议**　小屏重连长输出时，先应用尺寸再回放。断在半途时识别未结束的快照，恢复后核对实时输出没有重复混入历史。
