# ThinkRail

[JetBrains/thinkrail](https://github.com/JetBrains/thinkrail) @ [`048b200`](https://github.com/JetBrains/thinkrail/tree/048b200449cd5f6b686008084007c9b503a9dfe5)（2026-12-08）· 8.6k ★ · TypeScript（Bun、React、Electrobun 系统 WebView）· Apache-2.0 · JetBrains 孵化项目

## 定位

围绕 `pi` 编码 Agent 构建的「越用越懂项目」的 Agentic IDE：worktree 工作区、Monaco 编辑器、终端，加上与代码并存的 `SPEC.md` 规格图（spec graph），让项目意图跨会话保留。只运行 pi 一种 Agent，进程内调用。

## 功能全景与技术架构

**桌面或 Web → Bun 主机 → 进程内 pi 会话 → 工作树、产物和评审**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 工作区所有权 | 默认工作区就是项目目录，可附加用户自己创建的工作树，也可新建受管工作树。显示名和分支名相互独立。没有项目的聊天落到 Chats 容器，不假定有 Git。 | [workspaces](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/workspaces/SPEC.md) |
| 运行 | 每个聊天标签有独立的 pi 会话，持有创建时的模型和认证运行环境。新设置可用于后续聊天。扩展发起的对话框经 WebSocket 转给前端，答复再注入对应会话。 | [agent](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/agent/SPEC.md) |
| 上下文与委派 | 按工作区加载资源、技能与扩展，支持委派和后台命令。会话磁盘缓存和重启修复用于重新打开历史，防止残缺的调用与结果破坏下一次请求。 | [agent](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/agent/SPEC.md) |
| 规格与交付 | 规格图、待办和产物将任务过程留在聊天之外。工作树对应文件、终端、改动和分支评审。用户附加的目录不应在清理应用状态时被回收。 | [项目说明](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/README.md) · [workspaces](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/workspaces/SPEC.md) |
| 扩展与持久化 | 可独立发布的 pi 扩展与应用内扩展宿主分开。主机保存项目与工作区 JSON，前端布局留在本端。选择不同受管目录只影响新建工作树。 | [pi-extensions](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/pi-extensions/SPEC.md) · [persistence](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/persistence/SPEC.md) |

### 运行路径与状态归属

桌面启动宿主，服务端 AgentSessionManager 跟踪工作区代次和待发消息。DiskSessionCache 管磁盘记录，工作树注册表读 Git 实况，主机持久化模块负责原子写入。文件、会话、UI 布局分别有自己的恢复来源。

**源码入口**　[会话管理](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/agent/agentSessionManager.ts) · [磁盘缓存](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/agent/diskSessionCache.ts) · [桌面启动](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/apps/desktop/src/serverRuntime.ts) · [工作树登记](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/workspaces/worktreeRegistry.ts) · [JSON存储](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/persistence/persistence.ts) · [扩展宿主](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/apps/web/src/extensions/host.ts) · [产物校验](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/agent/artifactsGuard.ts)

## 发现已有工作树并处理失效记录

打开已有工作树时，候选列表加载失败与某个目录打开失败是两种状态。界面分别保存错误和正在打开的路径，可以在选择器内重试。

服务调用 Git 的机器可读列表，用 NUL 分隔记录和字段，解析绝对路径、可选分支以及 `prunable` 标记。路径相等性由规范化后的路径决定。Git 命令失败会抛出错误。

**Loom 验收建议**　用带空格路径、符号链接别名、分离 HEAD 与已失效目录测试选择器。读取失败时不要把空列表呈现成“还没有工作树”。

文档与实现　[README.md](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/README.md) · [worktreeRegistry.ts L10](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/workspaces/worktreeRegistry.ts#L10) · [ExistingWorktreeDialog.tsx L33](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/apps/web/src/panels/ExistingWorktreeDialog.tsx#L33) · [persistence.ts L139](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/packages/server/src/persistence/persistence.ts#L139)

[检索该产品的文档](../sources.html#a17) · [官方入口](https://thinkrail.ai/docs) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | React，Electrobun 系统 WebView |
| U2 后台 | Bun engine host |
| U3 与本机 Agent 的通信 | 只运行 pi，进程内调用 SDK |
| U4 / U5 状态与审批 | 进程内事件 |
| U6 客户端与后台 | HTTP + WebSocket，类型化协议包 |
| U7 存储 | host 用 JSON 文件保存项目与工作区等状态 |

### 实现细节

三层结构，写在仓库的 [architecture.md#L19-L60](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/architecture.md#L19-L60)：

- **Engine host**（`packages/server`）：在进程内运行 pi（`createAgentSession`），负责会话状态、持久化，通过 `Bun.serve` 提供 HTTP + WS。每个会话都会加载内置扩展：规格图、工作流、待办、可视化、结构化提问、联网。
- **Wire**（`packages/contracts`）：类型化、带版本的协议，是客户端与 host 唯一的耦合点。
- **UI**（`apps/web`）：移动优先的 React 客户端，作为静态资源独立发布；桌面版用 Electrobun 打包同一个 host，CLI 版启动 host 后打开浏览器；手机经 Tailscale 连接。
- `architecture.md` 有 20 多条编号的决策记录和不变量，可以作为 Loom 写架构文档的参照。

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✗ 仅 pi | — | — |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | — | — |
| B4 | 工具审批与权限档位 | ？ | — | — |
| B5 | 多会话并行 | ✓ | **多会话**：每个工作区多个聊天、各自模型；评审草稿可发给指定聊天 | 部分已有 |
| B6 | 项目 / 工作区 | ✓ | **无项目聊天**：每个聊天一个临时目录 | 可借鉴 |
| B7 | 模型选择 | ✓ | **自定义模型服务**：OpenAI 兼容端点 | 不适用 |
| B8 | 内置终端 | ✓ | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A01 | **Worktree 工作区**（A01 Worktree 隔离） | 每个工作区一个分支；PR 合并或关闭后，或静默一周后「沉降」，再次使用时恢复；可设天数后提示删除 | A01：001、005、008、010、011、012、013、014、016、018 | 可借鉴：worktree 清理策略 |
| A03 | **分支与 PR 状态**（A03 提交、推送与 PR） | 顶栏显示与 `origin` 的差距和 PR 状态；可发布、推送、生成 PR 描述；看 CI 与评审结论、合并 | A03：001、005、008、011、012、013、016、018 | 可借鉴 |
| A05 | **评审他人 PR**（A05 AI 辅助评审） | `/skill:reviewing-a-pr` 选择开放 PR 建工作区评审 | A05：002、009、011、013 | 可借鉴（低优先级） |
| A14 | **Insights**（A14 用量与额度） | 分析过往会话的表现 | A14：001、002、007、010、013、014、015、019 | 可借鉴（用量统计方向） |
| A18 | **全局搜索面板**（A18 全局搜索） | `⌘K` 搜聊天及消息、工作区、文件、规格、计划，带预览 | A18：010、015 | 可借鉴 |
| A19 | **规格图**（A19 项目知识与规格） | `SPEC.md` 图谱，Agent 用 `spec_*` 工具读、搜、维护；只读规格视图 | A19：007、013、014 | 可借鉴：与 Loom 调研模式的引用校验结合 |
| A19 | **产物目录**（A19 项目知识与规格） | Agent 产出（设计、图、报告）默认写到 git 忽略的 `.thinkrail/context/` | A19：007、013、014 | 可借鉴 |
| A32 | **扩展系统**（A32 插件 / 扩展） | 安装 pi 包或 ThinkRail 扩展（server + web 两半） | A32：003、008、012、015 | 不适用（当前） |
| A33 | **手机访问**（A33 远程、Web、手机访问） | 移动优先的 Web 客户端，经 Tailscale 连接 | A33：001、003、004、005、006、007、008、010、011、012、013、014、015 | 不适用（当前） |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| IDE 外壳 | Monaco 标签、git 状态文件树、终端、文档预览 | 部分不适用（Loom 不做编辑器） |
| 结构化提问与图表工具 | Agent 可问多选题、画 Mermaid、显示对比 | 可借鉴：Codex/Claude 的提问事件对应 UI |
| 多语言、主题、字体 | 8 种界面语言，主题 JSON | 不适用 |

## 值得参考的实现

- **工作区「沉降」**：按 PR 状态或静默时长自动收起，而不是直接删除，适合 Loom 以后的 worktree 列表。
- **把规格作为一等资料**：Agent 通过工具维护规格，UI 只读渲染。
- **协议包独立**：`packages/contracts` 是唯一耦合点，对应 Loom 的 LoomCore 协议类型。

## 不宜照搬

- 只支持 pi，进程内运行 Agent；Loom 需要外部 CLI 适配和进程隔离。
- UI 是 WebView；Loom 是原生 SwiftUI。
