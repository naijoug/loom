# Moltis

[moltis-org/moltis](https://github.com/moltis-org/moltis) @ [`31930aa`](https://github.com/moltis-org/moltis/tree/31930aaa183e14f82326461b4d7d8b384a2c72f4)（2026-12-10）· 3.0k ★ · Rust · MIT

> **初查记录（2026-12-10）**　只读了 README。星数排名靠后，因架构与 Loom 最接近（单一 daemon + 原生桌面客户端，经本机、HTTPS 或 SSH 连接）而补入详细调研。

## 定位

「Rust 写的安全、持久的个人 Agent 服务器」：一个二进制，所有命令在沙箱容器里执行，密钥不离开本机。README 给出了与 OpenClaw、Hermes Agent 的对比表：OpenClaw 约 110 万行应用代码，Hermes 约 15.2 万行，Moltis 约 27 万行 Rust，分 59 个 crate；Agent runner 与模型接口约 7500 行。[README.md](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/README.md)

## 功能全景与技术架构

**多端与渠道 → Rust 网关 → 会话和子 Agent → 工具、检查点与记忆**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 客户端与身份 | Web 和其他客户端连接常驻服务。配对请求、设备授权、撤销和重新登录分别管理，接入一台设备不会自动为第三方渠道建立账号连接。 | [authentication](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/docs/src/authentication.md) |
| 消息入口 | Telegram 可轮询，Discord 和 Slack 使用长连接，Teams 使用 webhook。部署前要看是否需要公网地址，以及各渠道是否支持语音、线程和交互消息。 | [channels](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/docs/src/channels.md) |
| 运行与工具 | 预设为子 Agent 指定模型和角色配置，浏览器通过 CDP 操作。Moltis 可拉起外部 ACP 程序，也可以用 `moltis acp` 接受宿主驱动，每进程服务一个客户端。 | [agent-presets](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/docs/src/agent-presets.md) · [browser-automation](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/docs/src/browser-automation.md) · [acp-server](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/docs/src/acp-server.md) |
| 历史和压缩 | 对话达到模型窗口边界时选择压缩策略，在成本和保真度之间取舍。模型可见摘要、记忆库和实际文件历史是三个不同的数据对象。 | [compaction](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/docs/src/compaction.md) |
| 恢复 | 写入或编辑前的 Hook 记录目标文件，按用户回合聚合。回退也考虑部分技能与记忆操作。不能从已覆盖的写入工具推断任意外部副作用都能逆转。 | [checkpoints](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/docs/src/checkpoints.md) |

### 运行路径与状态归属

网关初始化工具和访问策略，设备配对、模型调用、记忆管理、心跳与各平台沙箱分模块实现。ACP Server 把真实 Moltis 回合投射成宿主通知，外部 Agent 模式则反转调用方向。

**源码入口**　[配对设备](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/crates/gateway/src/pairing.rs) · [模型适配](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/crates/agents/src/model/mod.rs) · [网关初始化](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/crates/gateway/src/server/prepare_core.rs) · [记忆服务](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/crates/memory/src/manager.rs) · [心跳调度](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/crates/cron/src/heartbeat.rs) · [工具映射](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/crates/tools/src/map.rs) · [macOS隔离](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/crates/tools/src/sandbox/apple.rs)

## 配对请求过期和撤销一台已配对设备

新设备提出配对请求，已授权设备和等待批准的请求是两类记录。请求超时只影响这一次加入，撤销则影响一台已经加入的设备。

网关默认给请求五分钟有效期，写入设备标识、显示名、平台、公钥、随机值、状态与到期时间。验证端区分未配对、已撤销等结果，撤销后即使持有旧密钥也不能继续沿用原许可。

**Loom 验收建议**　设置页把待批准列表和已配对设备列表分开。测试过期后再批准、改名、撤销后重连，确认设备标识不依赖可重复的显示名。

文档与实现　[security.md](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/docs/src/security.md) · [pairing.rs L109](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/crates/gateway/src/pairing.rs#L109) · [pairing.rs L141](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/crates/gateway/src/pairing.rs#L141) · [pairing.rs](https://github.com/moltis-org/moltis/blob/31930aaa183e14f82326461b4d7d8b384a2c72f4/crates/gateway/src/methods/pairing.rs)

[检索该产品的文档](../sources.html#p20) · [官方入口](https://docs.moltis.org) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | Web UI（命令面板）；**原生桌面端（Rust / gpui）连接正在运行的 daemon，可走本机、HTTPS 或 SSH 隧道**；`moltis-swift-bridge`、`moltis-node-host` 支持原生宿主 |
| U2 常驻进程 | 单二进制 daemon；`moltis-gateway`（HTTP / WS、RPC、认证）约 3.7 万行 |
| U3 Agent loop | 自研（`moltis-agents`、`moltis-chat`）；子 Agent 委派、并行工具执行 |
| U4 模型 | 多 provider，含 OpenAI Codex、GitHub Copilot、本地模型 |
| U5 渠道 | Telegram、WhatsApp、Signal、Teams、Discord、Slack（工具卡片实时更新）、Matrix、Nostr |
| U6 控制面协议 | HTTP / WS RPC、GraphQL、webhook；ACP 双向 |
| U7 存储与记忆 | SQLite + 全文 + 向量；按 Agent 分记忆工作区；会话自动压缩；JSONL / Markdown 投影 |
| U8 执行隔离 | Docker / Podman / Apple Container，按会话隔离；WASM 工具 |

## 基础功能

B1–B8 均具备。认证用密码 + passkey（WebAuthn）+ API key，按 IP 限流；SSRF 防护解析 DNS 后拦截回环、私网、链路本地地址；拒绝跨源 WebSocket 升级；`BeforeToolCall` hook 可拦截任何工具调用。

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| A07 | 技能自动改进 | — | 不适用 |
| A09 | 导入 OpenClaw | `moltis-openclaw-import` | 参考 |
| A11 | 邮件与日历 | Gmail、Himalaya 邮件、本地持久 CalDAV | 不适用 |
| A14 | 检查点 | 修改技能和记忆前自动建检查点，可恢复；会话分支 | 可借鉴（ADE A08） |
| A17、A30 | ACP 双向 | 驱动外部 ACP Agent（`codex-acp`、`claude-agent-acp`、Cursor）；`moltis acp` 作为 ACP 服务端 | 已有（客户端侧） |
| A19、A20 | WASM、Vault | 静态加密 Vault（XChaCha20-Poly1305 + Argon2id）；`secrecy::Secret` 在释放时清零，并从工具输出中脱敏 | 参考 |
| A22 | 原生桌面端 | 钥匙串保存有作用域的 API key、证书锁定、原生 Markdown 流式渲染、**审批弹系统通知** | 可借鉴 |
| A25 | 语音 | 内置 STT、TTS | 不适用 |
| A28 | MCP、hooks | stdio + HTTP/SSE；15 种生命周期 hook，带断路器；破坏性命令守卫 | 参考 |
| A36 | 远程 | Tailscale；SSH 或节点远程执行；托管部署密钥并固定主机 | 参考（iOS 端） |
| — | 首次运行 | 浏览器打开引导页并预填设置码；可选信任一个限定域名的本地 CA，用于局域网 HTTPS；终端日志下方固定显示 Web UI 地址和 `ssh -L` 提示 | 参考 |
| — | 供应链 | GitHub artifact attestation、Sigstore 签名、YubiKey GPG 签名、SHA 校验和 | 参考 |

## 值得参考的实现

1. **客户端连接 daemon 的三种方式**：本机、HTTPS、SSH 隧道，凭据存钥匙串并带作用域，证书锁定。这与 Loom 规划中「iOS 端通过 loomd 与 Mac 通信」高度一致，可作为 [iOS 端](../../architecture/ios.md) 设计的对照。
2. **审批走系统通知**：桌面端在后台时，审批请求以系统通知送达。Loom 的「注意力与通知」（ADE 启示第 5 条）可直接照此实现。
3. **改动前检查点**：在 Agent 修改技能或记忆前自动建检查点。对应到 Loom，就是每回合在独立对象库给项目做快照。
4. **代码体量公开透明**：README 列出每个 crate 的行数和职责，便于审计。Loom 的 docs/architecture 可以加一张模块与职责表。

## 不宜照搬

- 59 个 crate 覆盖语音、硬件、Nostr 等，范围远超 Loom。
