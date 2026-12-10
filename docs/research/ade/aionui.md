# AionUi

[iOfficeAI/AionUi](https://github.com/iOfficeAI/AionUi) @ [`e108b6b`](https://github.com/iOfficeAI/AionUi/tree/e108b6b56b1a6eb99a00904878d0582f657b2908)（2026-11-05，默认分支最新提交）· 34.8k ★ · Electron + React（TypeScript）；内置 Agent 引擎在独立仓库 AionCore / aionrs（Rust）· Apache-2.0

> 按固定提交通过 GitHub API 读取 README、文件树和 `docs/prds/`。

## 定位

面向通用办公的「Cowork」桌面应用：自带 Agent 引擎，粘贴任意 API key 即可用；也自动检测本机已安装的 CLI Agent（Claude Code、Codex、Qwen Code、Gemini CLI、Goose、OpenCode、Kimi CLI 等），统一界面、并行会话。重点在 PPT / Word / Excel 生成、定时任务、聊天平台远程控制，而不是代码评审。

## 架构

- `packages/desktop/src`（约 1100 个文件）是主体；外部 Agent 主要通过 ACP 接入（`common/chat/acpToolCallOutput.ts`、`slash/acpMapping.ts`），扩展可以注册新的 ACP 适配器（`examples/acp-adapter-extension`）。
- 产品需求按场景写成 PRD：`docs/prds/conversations/acp/` 分为会话、消息、权限、显示、配置、可靠性、技能，每条需求注明实现差距与验收标准。[acp/README.md](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/prds/conversations/acp/README.md)

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 自动检测 CLI Agent | 识别已安装的 CLI，统一界面 | 已有 |
| 内置 Agent | 无需安装 CLI，API key 即用 | 不适用 |
| 并行会话 | 多 Agent 各自上下文同时运行 | 已有 |
| 统一 MCP 管理 | 按各 Agent 能力注入或同步 MCP | 不适用（Loom Chat 禁用 MCP） |
| YOLO 模式 | 取决于所选 Agent | 已有（全部授权） |
| 团队模式 | Leader 拆分任务，通过内置 Team MCP 委派给 Teammate；异步信箱共享结果；共享目录；每个 Agent 独立审批，侧栏显示待审批角标；沉默的成员自动标为失败 | 可借鉴（低优先级）；审批角标可借鉴 |
| 审批三选项 | 允许 / 始终允许（同类型 + 同对象，当前会话内）/ 拒绝；30 分钟未响应自动拒绝（PRD 标注尚未实现）；停止时取消审批；多个请求依次显示 | 可借鉴：「本会话始终允许」与超时 |
| 定时任务 | cron 无人值守运行 | 可借鉴（低优先级） |
| 预览面板 | 直接预览生成的文档、图片、网页 | 可借鉴（低优先级） |
| 办公文档助手 | PPT、Word、Excel 生成（OfficeCLI 与 skills） | 不适用 |
| WebUI 与聊天平台 | 浏览器、Telegram、飞书、钉钉、微信远程控制 | 不适用（当前） |
| 扩展 | 主题、ACP 适配器、助手、技能 | 不适用（当前） |

## 值得参考的实现

- **ACP 权限 PRD**：用户故事、正常流程、异常情况、各后端差异、验收标准，并写明「始终允许」在会话重置后清除。[acp/permissions.md](https://github.com/iOfficeAI/AionUi/blob/e108b6b56b1a6eb99a00904878d0582f657b2908/docs/prds/conversations/acp/permissions.md)
- **按场景拆分的 ACP PRD 目录**，可作为 Loom ACP 适配的验收清单。

## 不宜照搬

- 产品重心是通用办公与内置 Agent，与 Loom「编排本机编码 Agent」的定位不同。
- 聊天平台机器人远程控制本机 Agent，攻击面大。
