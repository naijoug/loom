# Happy

[slopus/happy](https://github.com/slopus/happy) @ [`104ff1e`](https://github.com/slopus/happy/tree/104ff1e33f29883853076e8ec6a2077bf186b664)（2026-12-10）· 25.0k ★ · TypeScript CLI 与中继服务；原生 iOS（Swift / UIKit）与 Android（Kotlin / Compose）· MIT

> 按固定提交通过 GitHub API 读取。本仓库是移动端、原始 CLI 和中继服务；桌面端（happy-desktop）和新的 Agent 运行时（happy-agent）在别的仓库，未调研。

## 定位

「离开电脑也能继续」：`happy claude` / `happy codex` 在终端包装原生 CLI，同一会话同步到手机端；设备间传输端到端加密。新版本强调多模型（Claude、Codex、Grok、Gemini、OpenCode、ACP Agent）、复用已有订阅、多人同时观看与操控同一会话。

## 架构

- `packages/happy-cli`：包装 Claude Code 与 Codex。Claude 会话在 **local 和 remote 两种模式间循环切换**：local 时用户直接在终端交互（原生 TUI）；手机端发来消息时切到 remote，通过 SDK 以程序方式驱动 Claude；用户回到终端按键时再切回 local，同一个 Claude 会话继续。[claude/loop.ts#L78-L115](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/claude/loop.ts#L78-L115)
- 统一的权限模式类型共 7 种，Codex 的模式在 SDK 边界映射。[loop.ts#L11-L20](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/claude/loop.ts#L11-L20)
- **加密**：tweetnacl（libsodium 兼容）box 加密；中继服务只存密文。[api/encryption.ts](https://github.com/slopus/happy/blob/104ff1e33f29883853076e8ec6a2077bf186b664/packages/happy-cli/src/api/encryption.ts)
- `happy-server`（Prisma）与 `happy-server-rs`（Rust 重写）做加密同步中继；`happy-push-server` 是 Cloudflare Worker，通过 APNs / FCM 推送。
- 测试夹具覆盖 Claude 会话 JSONL 的边界情况：重复的 assistant 回复、被中断取消的权限请求、SDK 与非 SDK 任务、限流错误、goal 状态（active / cleared / completed）。

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 包装原生 CLI | `happy claude`、`happy codex`，终端体验不变 | 部分已有（终端页托管 Agent） |
| 本地 ↔ 远程模式切换 | 同一会话在原生 TUI 与程序驱动之间来回 | 可借鉴：Loom 终端页与 Chat 共享会话 |
| 手机端 | 查看会话、发消息、审批、推送 | 不适用（当前） |
| 端到端加密同步 | 中继只见密文 | 不适用（当前）；如做远程访问必须如此 |
| 多人会话 | 邀请他人观看和操控 | 不适用 |
| 多模型、子 Agent 委派 | 每个任务选合适的模型 | 部分已有 |
| 复用订阅 | 使用已登录的 Claude / Codex 账号 | 已有（Loom 调用本机 CLI） |
| Claude goal 状态 | 从会话 JSONL 读取 goal 状态 | 可借鉴 |

## 值得参考的实现

- **local / remote 循环**：用一个状态机在「人直接用终端」和「程序驱动」之间切换，避免同一会话两个控制者同时在线。Agent Orchestrator 的 TUI ↔ Chat 交接是同一思路。
- **JSONL 边界夹具**：Loom 的 Claude stream-json 解析可以对照这些夹具补测试（重复回复、权限请求被中断）。

## 不宜照搬

- 依赖云中继与推送服务；Loom 目前只做本机。
