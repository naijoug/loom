# Leon

[leon-ai/leon](https://github.com/leon-ai/leon) @ [`c866310`](https://github.com/leon-ai/leon/tree/c86631087824368de2c88ce16620630a28bb11be)（2026-12-10）· 17.8k ★ · TypeScript（Node 24）· MIT

> **初查记录（2026-12-10）**　只读了 README；`core/context/ARCHITECTURE.md` 未读。

## 定位

2017 年开始、2019 年开源的个人助手，现在为 2.0 重写成 Agent 形态，还没有正式发布（「It is not ready yet」）。作者强调自己写 Agent loop，不套别人的：持续的 Agent 循环、在隔离 worker 中执行工具、渐进式上下文管理、多层记忆。桌面端计划在 2.0 alpha 提供，目前是 Web 预览。[README.md](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/README.md)

## 功能全景与技术架构

**用户档案与对话 → Brain 路由 → Agent 或受控技能 → 工具执行与记忆**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 模式 | Agent 模式持续选择下一步，Smart 负责选择适合的路径，Controlled 调用明确声明的本地技能与动作。前端应解释当前是开放任务还是确定性操作。 | [ARCHITECTURE](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/core/context/ARCHITECTURE.md) |
| 技能和工具 | 技能组织动作，动作调用工具中的函数。工具负责外部依赖与设置，服务与桥接端负责运行和连接。目录中可发现某个外部服务不等于已经安装并授权。 | [ARCHITECTURE](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/core/context/ARCHITECTURE.md) |
| 客户端 | 浏览器用 HTTP 提交命令并通过 SSE 补回持久事件，其他客户端也可走 Socket.IO。工作区保存说明及资料引用，解除会话与工作区的关系不要求删除原资料。 | [ARCHITECTURE](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/core/context/ARCHITECTURE.md) |
| 资料与身份 | 运行环境信息通过带有效期的上下文文件存取，临时上下文在档案级 SQLite 中。长期资料分常驻、每日和讨论记录，`OWNER.md` 保存整理后的个人画像。 | [ARCHITECTURE](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/core/context/ARCHITECTURE.md) · [LEON](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/core/context/LEON.md) |
| 主动研究 | Pulse 每次从现有线索中选至多一个主题研究，另行决定静默、保存还是通知。与本人前台任务分开排程，已有证据解决问题时可以归档。 | [ARCHITECTURE](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/core/context/ARCHITECTURE.md) |

### 运行路径与状态归属

Brain 将请求交给模型职责模块或技能路径。工具注册表描述可用函数，执行器负责调度，ContextManager 和 MemoryManager 分别管理即时环境与长期记录。2.0 处于开发期，旧网站教程不能直接代替此提交的运行说明。

**源码入口**　[请求路由](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/brain/brain.ts) · [模型执行](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/llm-manager/llm-duties/react-llm-duty.ts) · [工具调用](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/tool-manager/tool-executor.ts) · [能力目录](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/tool-manager/toolkit-registry.ts) · [环境资料](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/context-manager/context-manager.ts) · [记忆管理](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/memory-manager/memory-manager.ts) · [客户端连接](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/socket-server.ts)

## 常驻助手如何刷新设备上下文

Leon 的受控模式执行已定义的技能和动作，Agent 模式可以持续选择工具。架构文档把用户工作区的说明和资源引用与会话历史分开，解除工作区归属不代表删除引用源。

上下文文件有各自的有效期，管理器区分开机后台更新、周期更新和读取触发的更新。这样系统信息和长期资料可以采用不同频率。README 提醒旧版官网指南对应上一代，此处取仓库内的 2.0 设计。

**Loom 验收建议**　设备信息已过期且刷新超时时保留最后一次成功时间。切换项目时检查上一项目的资料不会被当成当前上下文。

文档与实现　[ARCHITECTURE.md L5](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/core/context/ARCHITECTURE.md#L5) · [context-file.ts L1](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/context-manager/context-file.ts#L1) · [context-manager.ts L60](https://github.com/leon-ai/leon/blob/c86631087824368de2c88ce16620630a28bb11be/server/src/core/context-manager/context-manager.ts#L60)

[检索该产品的文档](../sources.html#p12) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | 新 Web App（`localhost:5366/web-app/`）；桌面端规划中 |
| U3 Agent loop | 自研持续循环；独立的工具调用可在隔离 worker 中并发 |
| U7 存储与记忆 | 临时上下文、持久事实与偏好、每日摘要、近期讨论记忆，按 profile 隔离；需要时可回查原始对话 |

## 功能

| 编码 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|
| B4、B5 | ✓ | 工具声明自己的函数、设置、依赖和二进制，准备好后可复用；「原生技能」按显式动作执行，「Agent 技能」引导循环处理灵活任务，两者共用工具系统 | 参考 |
| A04 | 部分 | 按需检索相关记录 | — |
| A18 | 部分 | 工具在隔离 worker 中运行 | — |
| — | 生成式 UI（Aurora 组件库） | 在对话中渲染交互图表、表单 | 参考 |
| — | 大输出存为产物 | 工具大输出放进 artifacts，不占工作上下文；旧对话按需压缩 | 可借鉴 |
| — | Vibes | 按季节、时间、天气变化的界面氛围 | 不适用 |

## 值得参考的实现

- **大输出转产物**：与 T3 Code「超过 32 KiB 的粘贴变附件」同一思路。Loom 的工具活动面板可以把超长输出折叠为文件引用。
- **结构化回答组件**：Loom Research 报告目前是 Markdown，可以考虑为表格和图表提供原生组件。

## 不宜照搬

- 2.0 尚未发布，接口变化频繁，暂时不宜作为实现参考。
