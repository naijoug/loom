# OpenHarness / ohmo

[HKUDS/OpenHarness](https://github.com/HKUDS/OpenHarness) @ [`6007fcc`](https://github.com/HKUDS/OpenHarness/tree/6007fcc371541e3d37fc617965378b532e194698)（2026-12-10）· 16.3k ★ · Python · MIT

> **初查记录（2026-12-10）**　只读了 README。

## 定位

港大 HKUDS 的第二个项目。`oh` 是开源的 Agent harness（工具、技能、记忆、多 Agent 协作），面向研究者理解生产级 Agent 的内部结构；`ohmo` 是在它之上做的个人 Agent：在飞书、Slack、Telegram、Discord 中对话，它会自己开分支、写代码、跑测试、开 PR。**ohmo 跑在现有的 Claude Code 或 Codex 订阅上**，不需要额外 API key。[README.md](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/README.md)

## 功能全景与技术架构

**oh 交互或 ohmo 网关 → 会话运行池 → 工具和协作进程 → 规则与结果**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 两个入口 | oh 面向终端开发者，用来阅读仓库、改代码和运行验证。ohmo 在聊天渠道持续接收任务，保留个人助手身份和跨轮上下文。 | [项目说明](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/README.md) · [SHOWCASE](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/docs/SHOWCASE.md) |
| 脚本和复现 | 无界面调用适合 CI 或批处理。固定任务后可以比较不同模型供应商的工具调用和结果格式，避免把界面差异当成模型表现。 | [SHOWCASE](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/docs/SHOWCASE.md) |
| 对话与附件 | 消息网关接收斜杠命令和多模态附件，将对话映射到独立运行上下文。渠道接入、模型登录与实际工作目录需要分别准备。 | [项目说明](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/README.md) |
| 协作 | 可在前台任务之外拉起子进程队友，检查后台进度。角色间协作涉及权限同步，隔离执行环境与子进程生命周期要单独管理。 | [项目说明](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/README.md) · [SHOWCASE](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/docs/SHOWCASE.md) |
| 个性化 | 技能与插件控制可用能力。会话结束处理可以把事实合并成持久规则，和保存上一轮对话记录是两件事，应用到具体渠道前仍需确认启用路径。 | [项目说明](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/README.md) · [SHOWCASE](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/docs/SHOWCASE.md) |

### 运行路径与状态归属

ohmo 的 OhmoSessionRuntimePool管理消息与实例，session_storage 保存会话，OpenHarness 的 bridge 负责启动执行，沙箱与团队权限有各自模块。个性化处理和运行历史分开，便于独立复查长期变更。

**源码入口**　[会话启动](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/src/openharness/bridge/session_runner.py) · [规则提取](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/src/openharness/personalization/session_hook.py) · [网关实例](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/ohmo/gateway/runtime.py) · [会话存储](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/ohmo/session_storage.py) · [记忆模块](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/src/openharness/memory/agent.py) · [权限同步](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/src/openharness/swarm/permission_sync.py) · [沙箱会话](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/src/openharness/sandbox/session.py)

## 结束对话后如何形成可复用规则

OpenHarness 的个性化模块提供会话结束处理函数，把对话片段中可提取的事实整理为以后能读取的规则。此处核到的是底层函数，不能据此认定每个 ohmo 渠道都自动启用。

处理函数收集消息块里的文本，提取新事实并与已有事实合并，保存后再生成本地 Markdown 规则。没有文本或没有新事实时直接返回，新增数量按合并前后条目差计算。

**Loom 验收建议**　把助手的建议和用户明确确认的偏好分开。生成的规则进入可查看的变更列表，支持拒绝、修订和追溯来源，避免建议自动变成全局要求。

文档与实现　[README.md](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/README.md) · [session_hook.py L22](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/src/openharness/personalization/session_hook.py#L22) · [session_runner.py](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/src/openharness/bridge/session_runner.py)

[检索该产品的文档](../sources.html#p13) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | `oh` React TUI（Ink）；ohmo 通过 IM |
| U2 常驻进程 | ohmo gateway；`ohmo config` 改完可自动重启 |
| U3 Agent loop | 自研 harness；也能启动 OpenClaw、nanobot、Cursor 等 CLI Agent |
| U4 模型 | Claude / Codex 订阅、Copilot、Anthropic / OpenAI 兼容 API、Kimi、GLM、MiniMax 等；凭据按 profile 隔离 |
| U7 存储与记忆 | `~/.ohmo/`：`soul.md`、`identity.md`、`user.md`、`BOOTSTRAP.md`（首次启动的「落地仪式」）、`memory/`、`gateway.json` |

## 功能

| 编码 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|
| B6 | ✓ | [CronCreate](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/src/openharness/tools/cron_create_tool.py) 校验时区、时间表达式和消息或命令负载 | 参考 |
| B8 | ✓ | PermissionChecker 内置敏感路径保护；权限弹窗串行化，避免吞输入 | 参考 |
| A01、A02 | ✓ | soul / identity / user 三个文件 | 不适用 |
| A15、A16 | ✓ | 子进程队友在 headless worker 模式运行，可轮询；Agent 团队 | 不适用 |
| A17 | 部分 | ohmo 自己完成开分支到开 PR 的全流程 | 参考 |
| A28 | ✓ | MCP HTTP 传输、断线自动重连；按 JSON Schema 推断工具参数 | — |
| A35 | ✓ | Claude / Codex 订阅 | 已有 |
| — | Auto-Compaction | 压缩时保留任务状态和渠道日志，可跨多天运行 | 参考 |
| — | `oh --dry-run` | 不调用模型、工具、子 Agent，预览解析后的设置、认证状态、技能、命令、工具和 MCP 服务器，给出 ready / warning / blocked 结论和下一步建议 | 可借鉴 |

## 值得参考的实现

- **dry-run 就绪检查**：与 `loom agent doctor` 同类，但多了「这条提示可能命中哪些技能和工具」的预览，以及斜杠命令是只读还是有状态。Loom 可以给 doctor 加一个统一的 ready / warning / blocked 结论。
- **权限弹窗串行化**：多个并发审批时排队显示，避免输入被吞。Loom 多会话同时等待审批时需要同样处理。

## 不宜照搬

- harness 与个人 Agent 放在一个仓库里，定位不够聚焦。
