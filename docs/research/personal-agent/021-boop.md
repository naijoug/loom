# Boop

[raroque/boop-agent](https://github.com/raroque/boop-agent) @ [`3197913`](https://github.com/raroque/boop-agent/tree/31979130b1371acd9defbea115279a06c63c1fb4)（2026-12-10）· 1.4k ★ · TypeScript · MIT · 最近推送 2026-07-13

> **初查记录（2026-12-10）**　只读了 README。星数排名靠后，因为它与 Loom 驱动 Agent 的方式相同（Claude Agent SDK 或 Codex app-server，复用用户本机登录），所以补入详细调研。

## 定位

一个通过 iMessage 使用的个人 Agent，可选用 Claude Code 订阅或 Codex / ChatGPT 订阅运行，不需要单独的 API key。名字取自「会主动轻推你一下」：通过 iMessage 发提醒、草稿和跟进。作者明说这是个人项目，未针对成本和安全优化。[README.md](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/README.md)

## 功能全景与技术架构

**iMessage → Sendblue webhook → 调度 Agent → 专项 worker → 草稿和确认**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 沟通入口 | Sendblue 收发消息，入站请求需要校验并去重。终端开发安装与打包后的 macOS 运行目录分别配置，公网入口和本机调试面板有不同可见范围。 | [项目说明](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/README.md) |
| 执行分工 | 交互 Agent 负责记忆、分派、自动化和草稿。网页、文件与外部应用由专项 worker 使用。Claude 和 Codex 分别复用本机登录，其他连接仍需独立配置。 | [项目说明](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/README.md) |
| 草稿与自动化 | 对外动作先形成草稿，用户确认后再提交。重复任务可按时运行并主动推送。心跳检测卡住的任务，调试页面提供重试和用量查看。 | [项目说明](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/README.md) |
| 长期资料 | 短期、长期与永久记忆分层，回合后抽取，后台合并重复和矛盾。检索可选本地嵌入或远程服务，日常整理有提议、质疑和裁决步骤。 | [项目说明](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/README.md) |
| 可选本地能力 | 本机浏览器和 Apple 消息、备忘录、提醒事项连接默认关闭。启用后各受浏览器配置或系统权限约束，本地 Apple 连接按只读使用。 | [项目说明](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/README.md) |

### 运行路径与状态归属

本机服务接收 webhook 并调度执行，Convex 保存记忆、Agent 和草稿。Claude SDK 与 Codex app-server 适配器分别组装请求，交互 Agent 决定何时创建子任务。临时模型线程与长期用户身份由不同层维护。

**源码入口**　[Codex运行](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/server/runtimes/codex-app-server.ts) · [Claude运行](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/server/runtimes/claude.ts) · [交互调度](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/server/interaction-agent.ts) · [记忆抽取](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/server/memory/extract.ts)

## 用临时 Codex 线程承接长期聊天

用户从 iMessage 进入同一助手，可以选择 Claude 或 Codex。Codex 路径为这次请求创建临时线程，宿主传入指令、模型、工作目录与动态工具。长期聊天身份需要由宿主另外维护。

初始化显式启用实验能力，启动线程时指定 ephemeral，回合再按模式传沙箱策略。先安装完成等待器再发 turn/start，拿到回合 ID 后还会检查是否已经收到完成通知，以处理响应与事件的先后竞争。

**Loom 验收建议**　让测试替身先发结束事件再返回启动响应。界面只结束一次、没有永久转圈。重新打开旧聊天时明确哪些上下文由宿主重建。

文档与实现　[README.md](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/README.md) · [codex-app-server.ts L300](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/server/runtimes/codex-app-server.ts#L300) · [codex-app-server.ts L325](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/server/runtimes/codex-app-server.ts#L325) · [claude.ts](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/server/runtimes/claude.ts)

[检索该产品的文档](../sources.html#p21) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | iMessage（经 Sendblue）；React + Vite 调试面板 |
| U2 常驻进程 | 本机 Node 服务 + ngrok 隧道；`npm run dev` 每次重启自动注册 Sendblue webhook |
| U3 Agent loop | **Claude：Claude Agent SDK + 本机 Claude Code 登录；Codex：本机 Codex app-server + `codex login`** |
| U5 渠道 | Sendblue：入站签名校验、正在输入提示、webhook 去重 |
| U7 存储与记忆 | Convex 实时数据库；向量检索，本地 BGE-large 兜底 |

## 功能

| 编码 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|
| B5 | ✓ | [技能说明](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/README.md#L353)区分 Claude 与 Codex 的技能目录，[执行 Agent](https://github.com/raroque/boop-agent/blob/31979130b1371acd9defbea115279a06c63c1fb4/server/execution-agent.ts)承担实际操作，调度者不直接加载 | — |
| B8 | ✓ | **先起草再发送**：任何对外操作先生成草稿，用户确认后才执行 | 可借鉴 |
| A03 | ✓ | 每日三阶段对抗式记忆整合：提议者 → 反对者 → 评判者，合并重复、解决矛盾、清理噪声 | 参考 |
| A15 | ✓ | **调度者 + 工人**：交互 Agent 只有记忆、派生、自动化、草稿工具，网页、文件和集成都禁用；具体工作交给按任务派生的子 Agent | 可借鉴 |
| A17、A35 | ✓ | 见 U3 | 已有（同一路线） |
| A26 | 部分 | 可选：基于 Patchright 的本地 Chrome 配置，默认关闭 | 不适用 |
| A31 | ✓ | Composio；也可在 `server/integrations/` 加自己的 MCP | 不适用 |
| A32、A33 | ✓ | 调试面板：用量、已知成本、token、Agent 状态与时间线、记忆表格与力导图 | 参考 |
| — | 心跳与重试 | 卡住的 Agent 自动判失败，面板中可重试 | 参考 |
| — | Apple 本机数据 | 仅 Mac：只读的 iMessage、备忘录、提醒事项连接器，默认关闭，逐个开启 | 参考 |

## 值得参考的实现

1. **同一产品内并行支持 Claude Agent SDK 和 Codex app-server**：按用户选择的 runtime 切换，并有「provider-specific」的整合实现。说明在个人 Agent 场景下，「复用用户本机 CLI 登录」也是可行的产品路线，与 Loom 的选择相同。
2. **调度者权限最小化**：面向用户的主 Agent 不直接接触网页和文件，只负责派活。Loom 将来若做「项目助理」类会话，可以采用这种分层，降低注入风险。
3. **草稿再确认**：所有对外动作先生成草稿。Loom 中 Agent 要执行 `git push`、开 PR 等对外操作时，可以统一走「草稿卡片 → 确认」。

## 不宜照搬

- 依赖 Sendblue、Convex、Composio、ngrok 四个外部服务。
- 作者明确说明未做安全优化。
