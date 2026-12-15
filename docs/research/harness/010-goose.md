# goose

[aaif-goose/goose](https://github.com/aaif-goose/goose) @ [`1e8021b`](https://github.com/aaif-goose/goose/tree/1e8021b9d08d997240476e260dbf1ffa71e63626)（2026-12-10）· 57.5k ★ · Rust · Apache-2.0

> **初查记录（2026-12-10）**　原 block/goose，现属 Linux 基金会下的 Agentic AI Foundation。读取 README 与 `documentation/docs/`。

## 定位

两部分：**oi-kit** 是构建 Agent 的 Rust 组件（状态机、操作、工具、provider、上下文管理，可在原生应用、服务器、WebAssembly 中运行，可进程内加载本地模型）；**goose** 是用 oi-kit 做成的通用 Agent，有桌面应用和 CLI。[README.md](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/README.md)

## 功能全景与技术架构

**客户端 → 持久会话与状态机 → 扩展工具 → 结果、配方与调度**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 选择环境 | 终端和桌面可以配置模型、会话和扩展。内置能力以及外部服务都能以扩展方式加入，工具可用性依赖当前会话加载的扩展与授权。 | [using-extensions](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/documentation/docs/getting-started/using-extensions.md) |
| 权限 | 自主、人工和智能模式决定整体处理方式。具体工具还可设置单独权限。一次模型响应中，放行、拒绝和等待用户的工具需要分别形成结果。 | [tool-permissions](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/documentation/docs/guides/managing-tools/tool-permissions.md) |
| 可复用任务 | Recipe 把任务说明、输入和工具组合成可重复执行的流程。子配方允许复用阶段，文档仍将这一能力标成实验性，应记录版本。 | [subrecipes](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/documentation/docs/guides/recipes/subrecipes.md) |
| 并行委派 | 把范围清楚的工作交给子 Agent，各自收集上下文，再把结论送回主任务。独立上下文可降低主会话噪音，但工具许可仍需逐个核对。 | [subagents](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/documentation/docs/tutorials/subagents.md) |
| 异常与自动化 | 配方校验与调度分别处理定义是否可用以及何时执行。模型、扩展和工具出错有各自的反馈路径，恢复时应回到持久会话检查最后一步。 | [error-handling](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/documentation/docs/goose-architecture/error-handling.md) · [subrecipes](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/documentation/docs/guides/recipes/subrecipes.md) |

### 运行路径与状态归属

Rust 状态机在持久会话上按顺序应用运行步骤，SessionManager 维护历史，ExtensionManager 管装卸和工具，权限检查器产出决策。配方验证与调度复用同一运行能力，面向嵌入的 oi-kit 另有组件接口。

**源码入口**　[状态机](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/crates/goose/src/agents/state_machine/mod.rs) · [扩展管理](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/crates/goose/src/agents/extension_manager/mod.rs) · [会话存储](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/crates/goose/src/session/session_manager.rs) · [工具审核](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/crates/goose/src/permission/permission_inspector.rs) · [配方校验](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/crates/goose/src/recipe/validate_recipe.rs) · [调度实现](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/crates/goose/src/scheduler/full.rs)

## 一次模型请求包含多项工具时怎样授权

用户可选择自主、手动或智能审批。手动和智能模式还能调整具体工具。评估一轮调用时，某条需要确认不能代表整批都需要同样决定。

检查器把调用分为放行、拒绝和需确认，状态机再处理检查结果并按用户选择更新权限管理器。工具级规则与当前这一次答复拥有不同的有效期。

**Loom 验收建议**　同批放入已允许读取、禁止执行、待确认写入三类请求。只出现必要的审批卡，每个工具都要有独立结论，拒绝一项不能吞掉其他结果。

文档与实现　[goose-permissions.md L27](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/documentation/docs/guides/managing-tools/goose-permissions.md#L27) · [permission_inspector.rs L72](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/crates/goose/src/permission/permission_inspector.rs#L72) · [tool_approval.rs L54](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/crates/goose/src/agents/state_machine/tool_approval.rs#L54)

[检索该产品的文档](../sources.html#h10) · [官方入口](https://goose-docs.ai/docs) · [官网原始索引](https://goose-docs.ai/sitemap.xml) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | Rust；oi-kit 有 Python、Kotlin 绑定（覆盖 provider、流式、压缩） |
| HU2 核心架构 | **桌面应用在后台运行 `goose serve`，二者之间就是 ACP**；也可把 `goose serve` 放在远程机器上，桌面按证书指纹连接。[remote-goose-server.md](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/documentation/docs/guides/remote-goose-server.md) |
| HU3 模型层 | 85+ provider；进程内本地模型；**ACP provider**：把 Claude Code、Codex 当作模型提供方，goose 的扩展以 MCP 形式传给它们 |
| HU4 工具执行与隔离 | 工具权限；提示注入检测、「adversary mode」 |
| HU5 会话存储 | SessionManager 管理 SQLite 的 sessions.db，使用 WAL。[数据库名称](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/crates/goose/src/session/session_manager.rs#L40) · [连接模式](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/crates/goose/src/session/session_manager.rs#L1104) |
| HU6 前端形态 | 桌面（macOS、Linux、Windows）、CLI；Zed 经 ACP |
| HU7 对外接入 | `goose serve`（ACP）；oi-kit 库 |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 说明 |
|---|---|---|---|
| HB1–HB3 | 文件、Shell、检索 | ✓ | 内置 developer 扩展 |
| HB4 | 权限与审批档位 | ✓ | goose permissions、tool permissions |
| HB5 | 会话续接与历史 | ✓ | session management |
| HB6 | 上下文压缩 | ✓ | smart context management |
| HB7 | 多模型 | ✓ | — |
| HB8 | 项目指令文件 | ✓ | `.goosehints`、persistent instructions |
| HB9 | 非交互模式 | ✓ | running tasks |
| HB10 | MCP 客户端 | ✓ | 扩展就是 MCP 服务；支持 elicitation、roots |

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA18、HA31 | **Recipes** | 可分享的任务定义，支持子 recipe、会话 recipe | 可借鉴：可复用的 Research 模板 |
| HA01、HA19 | 子 Agent、自定义 Agent | `context-engineering/subagents.mdx`、`custom-agents.md` | — |
| HA16、HA17、HA20 | Hooks、技能、插件 | 同上目录 | — |
| HA09 | Code mode | `managing-tools/code-mode.md` | — |
| HA07 | 代码库分析 | `codebase-analysis.md` | — |
| HA22 | 安全 | 提示注入检测、分类 API 规格、adversary mode | 可借鉴 |
| HA41 | 远程服务器、手机访问 | 远程 `goose serve`；手机访问为实验功能 | 不适用（当前） |
| — | Tool shim | 让不支持工具调用的模型也能用工具 | — |

## 值得参考的实现

- **前后端之间直接用 ACP**：证明 ACP 足以做本机客户端与 Agent 服务之间的完整协议。Loom 的通用 ACP 适配器可以对照 goose 的用法检查覆盖面。
- **反向 ACP**：把外部 Agent 当作 provider，同时把自己的工具以 MCP 交给它。文档列出限制：不能 fork、resume，两边会话 ID 不同。[acp-providers.md](https://github.com/aaif-goose/goose/blob/1e8021b9d08d997240476e260dbf1ffa71e63626/documentation/docs/guides/acp-providers.md)

## 不宜照搬

- 已废弃的 CLI provider（包装命令行）被 ACP provider 取代，Loom 不应再走「包装 CLI 输出」的路线。
