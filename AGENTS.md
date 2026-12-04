# Loom 开发指南

外部账号操作前读取并遵循 `/Users/guojian/Workspace/naijoug/AGENTS.md`。此规则同样适用于临时 checkout。

Loom 是 macOS 原生 SwiftUI 客户端与 Swift CLI，两者调用 LoomCore。计划索引为 docs/PLANS.md。项目目录只用作 Agent 工作目录，用户资料存于独立的 Application Support 目录。旧代码从 archive/pre-swift-rewrite-2026-12-02 标签查阅。

运行 swift test、swift build 和 scripts/debug.sh build 验证修改。截图放 .designs/。测试使用临时 LOOM_DATA_DIR 和项目副本。保持用户已有文件与改动，真实 Agent 验收分别记录账号、网络或权限限制。文档与代码有已核实差异时按项说明位置和处理方式。
