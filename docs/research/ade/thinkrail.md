# ThinkRail

[JetBrains/thinkrail](https://github.com/JetBrains/thinkrail) @ [`048b200`](https://github.com/JetBrains/thinkrail/tree/048b200449cd5f6b686008084007c9b503a9dfe5)（2026-12-08）· 8.6k ★ · TypeScript（Bun、React、Electrobun 系统 WebView）· Apache-2.0 · JetBrains 孵化项目

## 定位

围绕 `pi` 编码 Agent 构建的「越用越懂项目」的 Agentic IDE：worktree 工作区、Monaco 编辑器、终端，加上与代码并存的 `SPEC.md` 规格图（spec graph），让项目意图跨会话保留。只运行 pi 一种 Agent，进程内调用。

## 架构

三层结构，写在仓库的 [architecture.md#L19-L60](https://github.com/JetBrains/thinkrail/blob/048b200449cd5f6b686008084007c9b503a9dfe5/architecture.md#L19-L60)：

- **Engine host**（`packages/server`）：在进程内运行 pi（`createAgentSession`），负责会话状态、持久化，通过 `Bun.serve` 提供 HTTP + WS。每个会话都会加载内置扩展：规格图、工作流、待办、可视化、结构化提问、联网。
- **Wire**（`packages/contracts`）：类型化、带版本的协议，是客户端与 host 唯一的耦合点。
- **UI**（`apps/web`）：移动优先的 React 客户端，作为静态资源独立发布；桌面版用 Electrobun 打包同一个 host，CLI 版启动 host 后打开浏览器；手机经 Tailscale 连接。
- `architecture.md` 有 20 多条编号的决策记录和不变量，可以作为 Loom 写架构文档的参照。

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| Worktree 工作区 | 每个工作区一个分支；PR 合并或关闭后，或静默一周后「沉降」，再次使用时恢复；可设天数后提示删除 | 可借鉴：worktree 清理策略 |
| 分支与 PR 状态 | 顶栏显示与 `origin` 的差距和 PR 状态；可发布、推送、生成 PR 描述；看 CI 与评审结论、合并 | 可借鉴 |
| 评审他人 PR | `/skill:reviewing-a-pr` 选择开放 PR 建工作区评审 | 可借鉴（低优先级） |
| IDE 外壳 | Monaco 标签、git 状态文件树、终端、文档预览 | 部分不适用（Loom 不做编辑器） |
| 多会话 | 每个工作区多个聊天、各自模型；评审草稿可发给指定聊天 | 部分已有 |
| 规格图 | `SPEC.md` 图谱，Agent 用 `spec_*` 工具读、搜、维护；只读规格视图 | 可借鉴：与 Loom 调研模式的引用校验结合 |
| 产物目录 | Agent 产出（设计、图、报告）默认写到 git 忽略的 `.thinkrail/context/` | 可借鉴 |
| Insights | 分析过往会话的表现 | 可借鉴（用量统计方向） |
| 全局搜索面板 | `⌘K` 搜聊天及消息、工作区、文件、规格、计划，带预览 | 可借鉴 |
| 无项目聊天 | 每个聊天一个临时目录 | 可借鉴 |
| 结构化提问与图表工具 | Agent 可问多选题、画 Mermaid、显示对比 | 可借鉴：Codex/Claude 的提问事件对应 UI |
| 扩展系统 | 安装 pi 包或 ThinkRail 扩展（server + web 两半） | 不适用（当前） |
| 自定义模型服务 | OpenAI 兼容端点 | 不适用 |
| 多语言、主题、字体 | 8 种界面语言，主题 JSON | 不适用 |

## 值得参考的实现

- **工作区「沉降」**：按 PR 状态或静默时长自动收起，而不是直接删除，适合 Loom 以后的 worktree 列表。
- **把规格作为一等资料**：Agent 通过工具维护规格，UI 只读渲染。
- **协议包独立**：`packages/contracts` 是唯一耦合点，对应 Loom 的 LoomCore 协议类型。

## 不宜照搬

- 只支持 pi，进程内运行 Agent；Loom 需要外部 CLI 适配和进程隔离。
- UI 是 WebView；Loom 是原生 SwiftUI。
