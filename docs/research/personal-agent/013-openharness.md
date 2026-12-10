# OpenHarness / ohmo

[HKUDS/OpenHarness](https://github.com/HKUDS/OpenHarness) @ [`6007fcc`](https://github.com/HKUDS/OpenHarness/tree/6007fcc371541e3d37fc617965378b532e194698)（2026-12-10）· 16.3k ★ · Python · MIT

> 只读了 README。

## 定位

港大 HKUDS 的第二个项目。`oh` 是开源的 Agent harness（工具、技能、记忆、多 Agent 协作），面向研究者理解生产级 Agent 的内部结构；`ohmo` 是在它之上做的个人 Agent：在飞书、Slack、Telegram、Discord 中对话，它会自己开分支、写代码、跑测试、开 PR。**ohmo 跑在现有的 Claude Code 或 Codex 订阅上**，不需要额外 API key。[README.md](https://github.com/HKUDS/OpenHarness/blob/6007fcc371541e3d37fc617965378b532e194698/README.md)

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
