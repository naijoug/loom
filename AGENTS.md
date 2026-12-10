# Loom 开发指南

外部账号操作前读取并遵循 `/Users/guojian/Workspace/naijoug/AGENTS.md`。此规则同样适用于临时 checkout。

Loom 是 macOS 原生 SwiftUI 客户端与 Swift CLI，两者经后台服务 loomd 调用 LoomCore。代码在 src/：共享引擎 src/Core，Mac 专属的 App、loomd、CLI 与 Xcode 工程在 src/macOS，测试替身在 src/TestSupport。文档只放 docs/：架构 docs/architecture/，计划索引 docs/plans/README.md，调研 docs/research/。项目目录只用作 Agent 工作目录，用户资料存于独立的 Application Support 目录。旧代码从 archive/pre-swift-rewrite-2026-12-02 标签查阅。

运行 swift test、swift build 和 scripts/debug.sh build 验证修改。修改 src/macOS/project.yml 后在 src/macOS 运行 xcodegen generate。架构有变化时同步更新 docs/architecture/。截图放 .designs/。测试使用临时 LOOM_DATA_DIR 和项目副本。保持用户已有文件与改动，真实 Agent 验收分别记录账号、网络或权限限制。文档与代码有已核实差异时按项说明位置和处理方式。

<!-- OPENWIKI:START -->

## OpenWiki

This repository has a generated `openwiki/` evidence index. It is optional just-in-time context, not required startup reading.

- Do not enumerate, preload, or search wikis at task start. Use retrieval when the user asks for it, when unfamiliar architecture or dependency behavior materially affects the task, or when source inspection leaves an important uncertainty. Stop once the question is grounded.
- When those conditions apply and OpenWiki retrieval tools are available, use `openwiki_search` for just-in-time context and `openwiki_read` for the relevant complete sections. If search returns `workspace_required`, ask which listed workspace to use and retry with its ID.
- Use `openwiki_list_workspaces` or `openwiki_list_wikis` when workspace membership itself needs to be discovered.
- If the retrieval tools are unavailable, read `openwiki/quickstart.md` and follow its links to the relevant pages.
- Treat source code and tests as authoritative. A brief's unknowns and review items are verification gaps, not automatic requirements.
- Prefer the narrowest quiet validation that proves the changed behavior. Preserve complete failure output.

Use the repository's documented maintenance process to refresh generated pages after source changes. Check its configuration and completed runs before relying on automatic updates. Do not hand-edit generated OpenWiki pages unless explicitly asked; prefer updating source code/docs and letting OpenWiki regenerate.

<!-- OPENWIKI:END -->
