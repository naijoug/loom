# Kilo Code

[Kilo-Org/kilocode](https://github.com/Kilo-Org/kilocode) @ [`ab82cc1`](https://github.com/Kilo-Org/kilocode/tree/ab82cc1e44dedcca6280cf30f57e539e9ffa266b)（2026-12-10）· 28.3k ★ · TypeScript · MIT

> **初查记录（2026-12-10）**　读取 README 与文件树（`packages/` 列表）。`main` 只收修复，新功能都进 `v2` 分支。

## 定位

「一体化 agentic 工程平台」：VS Code、JetBrains、CLI 三端。**Kilo CLI 是 OpenCode 的分支**，在其上加入 Kilo 平台能力（模型网关、云 Agent、PR 评审）。早期 VS Code 扩展源自 Roo Code / Cline 一系。[README.md](https://github.com/Kilo-Org/kilocode/blob/ab82cc1e44dedcca6280cf30f57e539e9ffa266b/README.md)

## 记住授权后如何查找和撤销

用户配置 Agent 能操作的资源后，还需要追查某一次自动放行来自哪条许可。对 IDE 与 CLI 共存的产品，必须能说明授权属于哪个项目。

核心的 `PermissionSaved` 服务提供列举、新增和按 ID 删除。查询可以按项目筛选，新增要求项目 ID、动作和资源列表，底层读取数据库权限表。这条路径能证明有持久权限记录，不能据此断定全部 IDE 共用同一数据库。

**Loom 验收建议**　在两个仓库分别允许相同工具，仅撤销其中一条。设置页应能按项目查看规则，并在下一次操作前反映撤销结果。

文档与实现　[agent-permissions.md](https://github.com/Kilo-Org/kilocode/blob/ab82cc1e44dedcca6280cf30f57e539e9ffa266b/packages/kilo-docs/pages/customize/agent-permissions.md) · [saved.ts L17](https://github.com/Kilo-Org/kilocode/blob/ab82cc1e44dedcca6280cf30f57e539e9ffa266b/packages/core/src/permission/saved.ts#L17) · [permission.ts](https://github.com/Kilo-Org/kilocode/blob/ab82cc1e44dedcca6280cf30f57e539e9ffa266b/packages/core/src/permission.ts)

[检索该产品的文档](../sources.html#h17) · [官方入口](https://kilo.ai/docs) · [官网原始索引](https://kilo.ai/docs/sitemap.xml) · [按功能对照](../README.md)

## 底层与接入

| 底层 | 实现 |
|---|---|
| HU1 语言与分发 | TypeScript；npm、安装脚本、Homebrew、AUR |
| HU2 核心架构 | 继承 OpenCode 的 core + server；`packages/` 另有 `kilo-vscode`、`kilo-jetbrains`、`kilo-indexing`、`kilo-memory`、`kilo-sandbox`、`kilo-gateway`、`kilo-telemetry` |
| HU3 模型层 | Kilo Gateway + 自带 key |
| HU4 工具执行与隔离 | `kilo-sandbox` 包（？机制） |
| HU5 会话存储 | 继承 OpenCode（SQLite 相关包） |
| HU6 前端形态 | VS Code、JetBrains、CLI、Web UI |
| HU7 对外接入 | 继承 OpenCode 的 server 与 SDK（？是否保留 ACP） |

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · ？ 未核实。HB1–HB10 继承 OpenCode。

## 附加功能

| 编码 | 功能 | 说明 | 对 Loom |
|---|---|---|---|
| HA02、HA19 | 模式 | Plan 等模式（先写方案和计划，再写代码） | — |
| HA07 | 代码索引 | `kilo-indexing` | — |
| HA14 | 记忆 | `kilo-memory` | — |
| HA41 | 云 Agent | Cloud Agent | 不适用 |
| HA34、HA37 | PR 评审 | 在 app.kilo.ai 配置自动评审 | — |
| HB9 | 自主模式 | 面向 CI/CD 的 Autonomous Mode | — |

## 值得参考的实现

- 说明 **OpenCode 已成为可分叉的 harness 底座**：Kilo 不自己写 Agent 循环，专注 IDE 与平台。

## 不宜照搬

- 功能与 Kilo 云平台绑定较深。
