# AionUi

[iOfficeAI/AionUi](https://github.com/iOfficeAI/AionUi) @ [`e108b6b`](https://github.com/iOfficeAI/AionUi/tree/e108b6b56b1a6eb99a00904878d0582f657b2908)（2026-11-05，默认分支最新提交）· 34.8k ★ · Electron + React（TypeScript）；内置 Agent 引擎在独立仓库 AionCore / aionrs（Rust）· Apache-2.0

> **初查记录（2026-12-10）**　按固定提交通过 GitHub API 读取 README、文件树和 `docs/prds/`。

## 定位

面向通用办公的「Cowork」桌面应用：自带 Agent 引擎，粘贴任意 API key 即可用；也自动检测本机已安装的 CLI Agent（Claude Code、Codex、Qwen Code、Gemini CLI、Goose、OpenCode、Kimi CLI 等），统一界面、并行会话。重点在 PPT / Word / Excel 生成、定时任务、聊天平台远程控制，而不是代码评审。

## 功能全景与技术架构

**桌面与 Web 对话 → AionCore 与平台桥接 → Agent、工具、文件预览**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 接入与配置 | 可选择已有 CLI、内置助手或自定义 Agent，配置模型和可用技能。ACP 能力由后端分别提供，斜杠命令、模型选项和权限卡需要映射到当前会话。 | [项目说明](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/readme.md) · [model-selector](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/prds/conversations/model-selector.md) |
| 单聊生命周期 | 创建、进入、发送、停止、重置和删除有独立操作。断连、启动超时、空闲释放以及会话迁移会影响再次进入时的连接状态。PRD 中多候选安装仍列为未实现。 | [session](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/prds/conversations/acp/session.md) · [reliability](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/prds/conversations/acp/reliability.md) |
| 协作与资料 | 成员分工和团队会话用于跨助手协作。文件作为上下文进入对话，预览面板承担生成内容的查看与保存，浏览器能力通过单独工具提供。保存被拒时应保留对话结果。 | [项目说明](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/readme.md) · [team-runtime-experience](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/prds/teams/team-runtime-experience.md) |
| 计划和渠道 | 定时任务需要解析要用的 Agent 配置。WebUI 可作为独立访问入口，聊天平台把来自不同渠道的消息接入助手。桌面端的本地文件操作并不自动成为远端权限。 | [webui](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/guides/webui.md) · [channels](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/prds/remote/channels/channels.md) |
| 扩展与运维 | 扩展可增加 ACP 适配、MCP 能力及界面。部署时分别排查核心程序是否可用、Web 服务是否可达、模型是否能返回，以及本地缓存是否正常。 | [项目说明](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/readme.md) · [reliability](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/prds/conversations/acp/reliability.md) |

### 运行路径与状态归属

Electron 侧负责准备核心程序和系统桥接，渲染进程处理命令映射、定时配置与预览。桌面侧提供 SQLite 驱动。WebUI 桥接直接和后端端口通信。公开的打包与客户端代码不足以还原每一个核心运行路径，PRD 的计划项仍需核实。

**源码入口**　[核心程序准备](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/packages/shared-scripts/src/prepare-aioncore.js) · [Web服务桥接](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/packages/desktop/src/process/bridge/webuiBridge.ts) · [浏览工具](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/packages/desktop/src/process/resources/builtinMcp/browserServer.ts) · [预览和保存](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/packages/desktop/src/renderer/pages/conversation/Preview/components/PreviewPanel/PreviewPanel.tsx) · [计划配置](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/packages/desktop/src/renderer/pages/cron/ScheduledTasksPage/resolveCronAgentConfig.ts) · [命令映射](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/packages/desktop/src/common/chat/slash/acpMapping.ts) · [SQLite驱动](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/packages/desktop/src/process/services/database/drivers/BetterSqlite3Driver.ts)

## “始终允许”的作用域

ACP 单聊中，审批卡展示操作及目标，用户可以拒绝、单次允许或记住选择。产品需求把记住的决定限定在当前会话，重置后需重新询问。需求文档自己把 30 分钟自动拒绝标为未完成，不能据此承诺超时行为。

共用审批接口提供查询、写入、清空和计数。基础实现把操作类型与可选标识序列化成键，存在内存 Map。适配器可以改写键的构造方式。桌面数据库另有 SQLite 驱动，不能由此推断授权一定跨重启保存。

**Loom 验收建议**　在两个会话里发起同名操作，再改变目标路径。检查许可是否只在界面承诺的范围内复用，并让停止后的卡片失效。

文档与实现　[permissions.md L9](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/prds/conversations/acp/permissions.md#L9) · [ApprovalStore.ts L37](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/packages/desktop/src/common/chat/approval/ApprovalStore.ts#L37) · [BetterSqlite3Driver.ts](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/packages/desktop/src/process/services/database/drivers/BetterSqlite3Driver.ts)

[检索该产品的文档](../sources.html#a03) · [官方入口](https://github.com/iOfficeAI/AionUi/wiki) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Electron + React |
| U2 后台 | Electron 主进程启动 AionCore（Rust）后端 |
| U3 与本机 Agent 的通信 | 外部 CLI 主要经 ACP；也有内置 Agent |
| U4 / U5 状态与审批 | ACP 权限请求 |
| U6 客户端与后台 | Electron IPC |
| U7 存储 | SQLite |

### 实现细节

- `packages/desktop/src`（约 1100 个文件）是主体；外部 Agent 主要通过 ACP 接入（`common/chat/acpToolCallOutput.ts`、`slash/acpMapping.ts`），扩展可以注册新的 ACP 适配器（`examples/acp-adapter-extension`）。
- 产品需求按场景写成 PRD：`docs/prds/conversations/acp/` 分为会话、消息、权限、显示、配置、可靠性、技能，每条需求注明实现差距与验收标准。[acp/README.md](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/prds/conversations/acp/README.md)

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✓ | **自动检测 CLI Agent**：识别已安装的 CLI，统一界面；**内置 Agent**：无需安装 CLI，API key 即用 | 已有；不适用 |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | — | — |
| B4 | 工具审批与权限档位 | ✓ | **YOLO 模式**：取决于所选 Agent | 已有（全部授权） |
| B5 | 多会话并行 | ✓ | **并行会话**：多 Agent 各自上下文同时运行 | 已有 |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ✓ | — | — |
| B8 | 内置终端 | ？ | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A11 | **审批三选项**（A11 审批规则） | 允许 / 始终允许（同类型 + 同对象，当前会话内）/ 拒绝；30 分钟未响应自动拒绝（PRD 标注尚未实现）；停止时取消审批；多个请求依次显示 | A11：001、014、018 | 可借鉴：「本会话始终允许」与超时 |
| A24 | **定时任务**（A24 定时任务与事件自动化） | cron 无人值守运行 | A24：001、002、004、008、009、010、011、012、013、014、015、018 | 可借鉴（低优先级） |
| A25、A26 | **团队模式**（A25 多 Agent 编排、团队、工作流；A26 Agent 间消息） | Leader 拆分任务，通过内置 Team MCP 委派给 Teammate；异步信箱共享结果；共享目录；每个 Agent 独立审批，侧栏显示待审批角标；沉默的成员自动标为失败 | A25：001、002、004、010、011、013、014、015；A26：004、015 | 可借鉴（低优先级）；审批角标可借鉴 |
| A29 | **统一 MCP 管理**（A29 MCP 与技能管理） | 按各 Agent 能力注入或同步 MCP | A29：002、007、010、012、013 | 不适用（Loom Chat 禁用 MCP） |
| A32 | **扩展**（A32 插件 / 扩展） | 主题、ACP 适配器、助手、技能 | A32：008、012、015、017 | 不适用（当前） |
| A33、A34 | **WebUI 与聊天平台**（A33 远程、Web、手机访问；A34 IM 渠道） | 浏览器、Telegram、飞书、钉钉、微信远程控制 | A33：001、004、005、006、007、008、010、011、012、013、014、015、017；A34：010、015 | 不适用（当前） |
| A36 | **预览面板**（A36 内置浏览器与预览） | 直接预览生成的文档、图片、网页 | A36：004、005、008、010、011、012、013、015、018 | 可借鉴（低优先级） |

其他功能（不在功能分层中）：

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 办公文档助手 | PPT、Word、Excel 生成（OfficeCLI 与 skills） | 不适用 |

## 值得参考的实现

- **ACP 权限 PRD**：用户故事、正常流程、异常情况、各后端差异、验收标准，并写明「始终允许」在会话重置后清除。[acp/permissions.md](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/prds/conversations/acp/permissions.md)
- **按场景拆分的 ACP PRD 目录**，可作为 Loom ACP 适配的验收清单。

## 不宜照搬

- 产品重心是通用办公与内置 Agent，与 Loom「编排本机编码 Agent」的定位不同。
- 聊天平台机器人远程控制本机 Agent，攻击面大。
