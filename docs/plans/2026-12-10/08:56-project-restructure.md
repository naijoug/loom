# 项目目录重整

2026-12-10 · 已在工作树完成，未提交。

## 1. 需求

用户反馈：根目录有之前遗留的内容，项目结构需要重新规划。

1. 只保留一个文档目录。
2. 代码统一放进 `src/`。
3. `src/` 下单独有 macOS 目录；以后要加能与 Mac 端通信的 iOS 手机端，结构要为此留好位置。
4. 更新 README、计划索引等文档，并把当前技术架构整理到单独的架构目录。

## 2. 清理

以下内容未被 git 跟踪，也不被当前代码、脚本或文档引用，已移到废纸篓（可从废纸篓恢复）：

| 路径 | 说明 |
| --- | --- |
| `src/`、`experiments/`、`.uploads/`、`.pnpm-store/` | Tauri 时期留下的空目录 |
| `.loom/` | 旧版写在项目目录里的 dogfood 资料（schemaVersion 1）。新版资料在 Application Support |
| `.tmp/` | 2026-09 至 10 月 Tauri 版本的验证输出 |
| `.ref/` | CEF、craft-agents、Codex 等参考仓库与 Python 工具链（约 3.6 GB） |
| `scripts/__pycache__/`、`.DS_Store` | 缓存 |

保留：`.orca/`（Orca 管理的 git worktree，仍在 `git worktree list` 中）、`.claude/`、`.codex/`、`.vscode/`（本机工具配置）、`.designs/`（截图目录），均加入 `.gitignore`。

## 3. 新结构

| 原路径 | 新路径 |
| --- | --- |
| `Sources/LoomCore`、`Sources/LoomSystem` | `src/Core/LoomCore`、`src/Core/LoomSystem` |
| `Tests/LoomCoreTests` | `src/Core/Tests` |
| `App/` | `src/macOS/App` |
| `Sources/LoomDaemon`、`Sources/LoomCLI` | `src/macOS/Daemon`、`src/macOS/CLI` |
| `Tests/LoomUITests` | `src/macOS/UITests` |
| `Packaging/`、`project.yml`、`LoomDesktop.xcodeproj` | `src/macOS/` 下同名 |
| `Tests/Fixtures`、`Tests/RuntimeHost` | `src/TestSupport/Fixtures`、`src/TestSupport/RuntimeHost` |
| `docs/PLANS.md` | `docs/plans/README.md` |

- `Package.swift` 保留在根目录，为每个 target 写明 `path:`；target 和产物名不变，`swift build` / `swift test` 用法不变。
- `project.yml` 的本地包路径改为 `../..`，用 XcodeGen 2.44.1 重新生成工程。
- `scripts/*.py`、`scripts/debug.sh`、`.github/workflows/native.yml` 改为新路径。
- 共享引擎放在 `src/Core`，Mac 专属的 App、`loomd`、`loom` 放在 `src/macOS`。iOS 端的目录和协议层拆分方案见 [架构 · iOS 规划](../../architecture/ios.md)。

## 4. 文档

- 新增 `docs/README.md` 和 `docs/architecture/`（总览、运行时、数据、macOS 客户端、iOS 规划）。
- 根 README 增加「项目结构」一节，更新 Xcode 工程路径。AGENTS.md 更新计划索引和架构文档的位置。
- 2026-12-10 之前的计划记录保留原文，其中的 `Sources/`、`App/`、`Tests/` 路径按上表对应。

## 5. 偏差

- `openwiki/` 仍在根目录。它由 `.github/workflows/openwiki-update.yml` 每日按 `openwiki/` 路径生成并提 PR，移动需要同时改 OpenWiki 配置，本轮未改。现有页面描述的是 Tauri 版本，内容已过时，待工作流下次运行时重新生成。（2026-12-14 补注：OpenWiki 已卸载，`openwiki/` 与该工作流已删除。）

## 6. 验证

- `swift build`、`swift test`：25 个测试，1 个跳过，0 失败。
- `scripts/debug.sh build`：成功，`Loom.app/Contents/Library/` 下有 `loomd` 与 LaunchAgent plist。
- `xcodebuild … build-for-testing`：UI 测试包编译成功，`acp-peer`、`claude`、`terminal-agent` 三个 fixture 已打进测试包资源。未运行 XCUITest（会接管桌面），CI 的 `native.yml` 会运行。
- `python3 scripts/smoke.py`：通过。
- `python3 scripts/p1-acceptance.py`：通过。`src/TestSupport/RuntimeHost` 按新相对路径 `../../..` 引用根包并成功构建，Codex 与 Claude 假程序各完成三回合及允许/拒绝审批。
- 文档相对链接检查：除 2026-12-02 运行时计划中两处早已删除的文件（`AgentSettingsView.swift`、`TerminalWindow.swift`）外全部可达。
