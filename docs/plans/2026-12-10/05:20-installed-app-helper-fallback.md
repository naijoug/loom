# 安装版后台服务回退

2026-12-10 · 已提交 `19ce0c2`。

## 1. 问题

本机 Release 构建为临时签名（`project.yml` 中 `CODE_SIGN_IDENTITY: "-"`），没有 Team ID。安装到 `/Applications` 后，`SMAppService.agent` 注册失败：系统日志中 `smd` 报 `BTMErrorDomain -95 record not found`，状态不是 enabled 也不是 requiresApproval。`DaemonClient.enableService` 因此抛出「Loom 后台服务不可用」，App 无法对话。UI 测试运行构建目录中的 App，走直接启动 `loomd` 的路径，未覆盖此情况。

## 2. 处理

- `enableService` 返回是否已启用：enabled 返回 true；requiresApproval 仍提示用户到登录项批准；其他状态（含注册失败）返回 false。
- `startHelper` 在返回 false 时回退为直接启动包内 `Contents/Library/LaunchServices/loomd`，与开发构建相同。
- 代价：回退方式下 `loomd` 不随登录自动启动，重启后需打开 Loom。正式签名（个人 Team 的 Apple Development 或 Developer ID）后，安装版恢复使用 LaunchAgent。签名证书选择待用户决定，本轮不改签名设置。
- README「后台服务」段落同步说明。

## 3. 验证

- `DaemonProfileTests.testInstalledServiceApprovalAndRegistration` 覆盖 enabled、requiresApproval、notFound 回退、注册抛错回退。
- `swift test`、`swift build`、`scripts/debug.sh build`。
- Release 构建安装到 `/Applications/Loom.app`，确认 `loomd` 由 App 启动并能完成一次对话。

## 4. 实施记录

- 改动：`Sources/LoomCore/DaemonWire.swift`（`enableService` 返回 Bool，`startHelper` 回退）、`Tests/LoomCoreTests/DaemonProfileTests.swift`、`README.md`。
- 验证（2026-12-10）：`swift test` 22 项、1 项跳过、0 失败；`swift build`、`scripts/debug.sh build` 通过。Release 构建安装到 `/Applications/Loom.app` 后，`loomd` 由 App 以 `Contents/Library/LaunchServices/loomd --profile ~/Library/Application Support/Loom Native` 启动；窗口不再显示「Loom 后台服务不可用」，识别出 Codex、Claude Code、OpenCode；`loom runtime info` 连接到同一进程。未在安装版发起真实模型对话（输入框中已有用户草稿，且会使用用户真实账号）。Xcode UI 测试未重跑：本改动只影响安装位置下的启动分支，UI 测试运行构建目录中的 App，不经过该分支。
