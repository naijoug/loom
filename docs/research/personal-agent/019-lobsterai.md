# LobsterAI

[netease-youdao/LobsterAI](https://github.com/netease-youdao/LobsterAI) @ [`329ab0d`](https://github.com/netease-youdao/LobsterAI/tree/329ab0dd275d8abf9eab6cdf164175763a78e4b9)（2026-12-10）· 6.5k ★ · TypeScript（Electron）· MIT

> **初查记录（2026-12-10）**　只读了 README。

## 定位

网易有道的开源桌面 AI Agent：「在你电脑上做实事」。用自然语言描述任务，它读文件、跑工具、驱动浏览器、编辑 Office 文档，交回完成的结果；也可以从手机上的 IM 指挥它。内置 DeepSeek Harness（DSH）runtime，关闭了上游遥测。和其他产品相比，它最像「桌面 Cowork App + 个人 Agent」的结合，也是本组里与 Loom 形态最接近的一个。[README.md](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/README.md)

## 功能全景与技术架构

**Electron 桌面与 IM → Cowork → 内置 DSH → 宿主工具与交付物**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 工作入口 | 桌面建立任务并设置工作区、模型及权限，IM 也能发起或跟进工作。多账号和多个机器人需要明确绑定哪个 Agent 和哪个会话。 | [项目说明](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/README.md) |
| 交付物 | 聊天中可以生成文件，在桌面预览与编辑 Office 资料。浏览器、文件、Shell、MCP 和电脑操作由宿主工具提供。产物要保留回到原会话和实际路径的入口。 | [项目说明](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/README.md) |
| 连续工作 | 工具审批、向用户提问、重试未发送内容和编辑消息是不同交互。原生会话与产品记录要维持关联，用户换模型后还需确认哪次运行已接受本次变更。 | [项目说明](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/README.md) |
| 计划与渠道 | LobsterScheduler 负责日程，IM 驱动把入站和回信送回对应平台。模型连接、外部应用授权和渠道配置分别决定哪些后台工作能完成。 | [项目说明](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/README.md) |
| 版本辨识 | 仓库早期架构页将 OpenClaw 与 `yd_cowork` 并列。该版 README 说明使用随包的 DeepSeek Harness，当前路由构造时绑定 `dshRuntime`。旧文和迁移记录只用于理解历史。 | [项目说明](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/README.md) · [architecture-openclaw-gui-cowork](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/docs/architecture-openclaw-gui-cowork.md) · [openclaw-v2026.8.1-migration-audit](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/docs/openclaw-v2026.8.1-migration-audit.md) |

### 运行路径与状态归属

React 与 Redux 经 preload IPC 调用 Electron 主进程。Cowork 持有会话、SQLite、权限、产物及调度。DSH 适配器处理模型与执行事件，宿主工具包和渠道包分别处理本机能力与消息。旧名称仍可能出现在兼容类型里。

**源码入口**　[审批分派](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/src/main/coworkPermissionIpc.ts) · [DSH适配](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/src/main/libs/agentEngine/dshRuntimeAdapter.ts) · [技能界面](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/src/renderer/components/skills/SkillsManager.tsx) · [任务调度](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/src/main/scheduledTask/lobsterScheduler.ts) · [IM存储](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/src/main/im/imStore.ts) · [引擎选择](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/src/main/libs/agentEngine/coworkEngineRouter.ts)

## 同一张交互卡背后的不同答复路径

看起来相似的卡片可能是本地问卷、运行时追问或工具审批。本地问题可以直接交给已有回调，运行时请求则需要交回执行端并等待相应结果。

桌面 IPC 先校验请求 ID 和决定，再查审批或问题快照，解析所属会话并记录当前账号。提交带有独立 ID，分派前和异步返回时再次检查访问权。持久请求读不到时不能按普通表单处理。

**Loom 验收建议**　在答复发出和回执到达之间切换账号，再打开原会话。旧结果不能显示到新账号，本地表单也不能替代运行时的确认记录。

文档与实现　[README.md](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/README.md) · [coworkPermissionIpc.ts L28](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/src/main/coworkPermissionIpc.ts#L28) · [permissions.ts](https://github.com/netease-youdao/LobsterAI/blob/329ab0dd275d8abf9eab6cdf164175763a78e4b9/src/main/ipcHandlers/cowork/permissions.ts)

[检索该产品的文档](../sources.html#p19) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | Electron 桌面端（macOS、Windows）；悬浮球 |
| U3 Agent loop | DSH runtime；DSH 插件 |
| U4 模型 | 登录后用内置模型（DeepSeek、Kimi、Qwen、GLM、MiniMax 等），或自带 OpenAI、Anthropic、Gemini、Ollama 等的 key |
| U5 渠道 | 内置 DSH channels：微信、企业微信、钉钉、飞书、QQ、Telegram、Discord；多实例平台可把不同 bot 路由到不同 Agent |
| U7 存储与记忆 | 本地 Markdown：`AGENTS.md`、`MEMORY.md`、`SOUL.md`、`USER.md`、每日笔记；SQLite 调度器 |

## 功能

| 编码 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|
| B7、B8 | ✓ | **Cowork 会话**：长任务流式进度、工具时间线、会话分叉、自动压缩；权限预设 `read-only` / `workspace-write` / full，加交互式审批 | 已有三档 |
| B6 | ✓ | `LobsterScheduler`：模板、运行日志、每个任务独立工作目录、结果自动发到 IM | 可借鉴 |
| A14 | 部分 | 会话分叉 | 见 ADE A07 |
| A15、A16 | ✓ | 独立人格、模型、技能、工作目录的多个 Agent；Expert Plaza；子 Agent 与跨 Agent 委派可见 | 不适用 |
| A22 | ✓ | 桌面端；悬浮球用于快捷提问、截图、对选中文本操作（翻译、朗读） | 参考 |
| A26 | ✓ | 内置浏览器（标签页、保存登录、passkey、可视标注）；桌面 GUI 自动化 | 不适用 |
| A28 | ✓ | 本地 stdio 或远程 Streamable HTTP / SSE MCP，OAuth 登录，按服务器过滤工具 | — |
| — | 产物侧栏 | HTML、SVG、Mermaid、图片、视频、PDF、Office 文件在侧栏实时预览，可一键分享链接 | 可借鉴 |
| — | Office 实时编辑 | `.docx`、`.xlsx`、`.pptx` 由 Agent 桥接实时编辑 | 不适用 |
| — | Library | 汇总所有会话生成的本地产物 | 可借鉴 |

## 值得参考的实现

1. **权限预设命名**：`read-only` / `workspace-write` / full 与 Codex 的沙箱档位同名，用户迁移成本低。Loom 三档的命名可以向它靠拢。
2. **产物侧栏 + Library**：会话生成的文件集中展示和预览。Loom 的 Research 右侧已是源码面板，Chat 可以加一个「本会话改动和产物」侧栏，这与 ADE 调研中的 diff 审阅缺口是同一件事。
3. **定时任务各有工作目录**：每个任务绑定目录，结果投递到指定渠道。Loom 的定时任务可绑定项目。

## 不宜照搬

- 默认引导登录以使用内置模型；Loom 应继续只用用户本机已登录的 CLI。
