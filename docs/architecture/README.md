# Loom 技术架构

本目录描述 2026-12-23 时的代码结构与运行方式，以源码为准；发现文档与代码不一致时，先改代码或文档中错误的一方，再更新这里。

| 文档 | 内容 |
| --- | --- |
| 本页 | 分层、进程模型、目录与构建产物 |
| [runtime.md](runtime.md) | `loomd` 本机协议、一次回合的执行路径、Agent 适配器、审批 |
| [data.md](data.md) | 资料目录、SQLite 表、socket、终端与日志的保存范围 |
| [macos-app.md](macos-app.md) | SwiftUI 客户端的页面与文件划分 |
| [ios.md](ios.md) | iOS 端与 Mac 通信的规划（未实现） |

## 分层

```mermaid
flowchart LR
  subgraph macOS["src/macOS（只在 Mac 上运行）"]
    App["Loom.app<br/>SwiftUI"]
    CLI["loom<br/>命令行"]
    Daemon["loomd<br/>后台服务"]
  end
  subgraph Core["src/Core（共享引擎）"]
    LoomCore["LoomCore<br/>Store · Runtime · Adapters · DaemonClient/Host"]
    LoomSystem["LoomSystem (C)<br/>进程监管 · PTY · Unix socket · shell 探测"]
  end
  Agents["本机 Agent CLI<br/>Codex · Claude Code · OpenCode · ACP"]
  APIs["模型服务商 API<br/>OpenAI 兼容 · Anthropic"]
  DB[("runtime.sqlite")]

  App -- "DaemonClient<br/>JSON-RPC over Unix socket" --> Daemon
  CLI -- "同上" --> Daemon
  Daemon --> LoomCore
  App -.-> LoomCore
  CLI -.-> LoomCore
  LoomCore --> LoomSystem
  LoomCore --> DB
  LoomCore -- "子进程 stdio / PTY" --> Agents
  LoomCore -- "Loom Agent · HTTPS / SSE" --> APIs
```

- **LoomSystem**：C 写的系统调用封装（[LoomSystem.h](../../src/Core/LoomSystem/include/LoomSystem.h)）。`loom_supervise` 让子进程随宿主退出而回收，`loom_terminal_*` 创建和调整 PTY，`loom_socket_*` 处理私有 Unix socket，`loom_capture_shell` 有时限地读取登录 shell 环境。链接系统 `sqlite3`。
- **LoomCore**：全部业务逻辑。客户端（App、CLI）只用其中的 `DaemonClient` 和公开数据类型；`loomd` 用 `runDaemon` 承载 `Store`、`AgentRuntime`、`PermissionBroker` 和 `NativeTerminals`。
- **loomd**（[src/macOS/Daemon/main.swift](../../src/macOS/Daemon/main.swift)）：每个资料目录一个实例，独占 SQLite 写入并运行 Agent。窗口或 CLI 退出后回合继续。
- **loom**（[src/macOS/CLI/](../../src/macOS/CLI/)，入口 [main.swift](../../src/macOS/CLI/main.swift)）：与桌面对等的命令行客户端，也是验收脚本的驱动入口。
- **Loom.app**（[src/macOS/App/](../../src/macOS/App/)）：单窗口 SwiftUI 客户端，把 `loomd` 与 LaunchAgent plist 打包进 App。

App 和 CLI 不直接读写数据库，所有状态都经 `loomd` 读取；这让桌面与终端可以交替操作同一会话，也是将来 iOS 端接入的基础（见 [ios.md](ios.md)）。

## 进程模型

1. 客户端创建 `DaemonClient`，按资料目录算出 socket 路径并连接。连不上时，安装版先通过 `SMAppService` 注册随包的 LaunchAgent；未获允许的安装版、临时签名构建、开发构建和独立 CLI 直接启动同目录或包内的 `loomd`。CLI 先解析自身路径的符号链接，因此经 `~/.local/bin/loom` 链接运行包内 CLI 时找到的是同一个包里的 `loomd`。
2. 每个连接先 `hello` 握手（主版本 `1`、帧上限、资料目录一致性、能力列表，见 [runtime.md](runtime.md#本机协议)），然后只发一个请求。
3. `loomd` 为每个运行中的回合启动 Agent 子进程，事件提交到 SQLite 后才对订阅者可见。客户端用 `run.subscribe` 加游标长轮询拉取事件。
4. 交互终端是 `loomd` 持有的 PTY；窗口断开后进程继续运行，再次 attach 时恢复屏幕快照。

## 目录

```
loom/
├── Package.swift          SwiftPM 清单：LoomSystem、LoomCore、loomd、loom、LoomCoreTests
├── src/
│   ├── Core/
│   │   ├── LoomSystem/    C 系统封装
│   │   ├── LoomCore/      共享引擎，按领域分目录：
│   │   │   ├── Models/        跨层数据类型：Agent、Conversation/Turn、AccessMode、QueuedTurn
│   │   │   ├── Storage/       SQLite Store、运行日志 RunJournal、回合快照与撤销
│   │   │   ├── Agents/        AgentCall 与各适配器（Codex、Claude、OpenCode、ACP）、Agent 设置、登录 shell 环境；Process/ 为子进程管道与一次性命令 `Command`；LoomAgent/ 为自带 Agent 的循环与工具
│   │   │   ├── Providers/     模型服务商：设置与密钥、OpenAI / Anthropic 两种流式协议
│   │   │   ├── Bot/           Loom Bot：身份与记忆文件、定时任务
│   │   │   ├── Runtime/       回合执行：Service、AgentRuntime、审批、重试记录、下一轮队列、用量、回合时限
│   │   │   ├── Timeline/      工具事件、单轮快照、分页读取
│   │   │   ├── Conversations/ 关注状态、改名 / 置顶 / 归档 / 删除 / 搜索、阅读锚点、项目文件索引
│   │   │   ├── Projects/      审阅闭环：未提交改动与提交、项目检查、diff 行与评论；Worktree；项目内安全读文件
│   │   │   ├── Research/      Research 提示词、研究方式、引用校验、产品资料库
│   │   │   ├── Planning/      任务与项目计划文档
│   │   │   ├── Markdown/      Markdown 解析与解析缓存、标题目录与网页链接
│   │   │   ├── Terminals/     loomd 持有的原生终端
│   │   │   ├── Release/       版本号 LoomVersion、命令行工具链接 CommandLineInstaller
│   │   │   └── Daemon/        本机协议：DaemonWire、DaemonClient、DaemonHost（+Dispatch、+Conversations、+Projects、+Checks、+Worktrees、+Library、+Plan、+Bot、+Restart）、DaemonServer、DaemonProfile
│   │   └── Tests/         LoomCoreTests（swift test）
│   ├── macOS/
│   │   ├── App/           SwiftUI 客户端：State/、Window/、Features/、Components/（见 macos-app.md）
│   │   ├── Daemon/        loomd 入口
│   │   ├── CLI/           loom：main.swift 路由，Commands/ 每组命令一个文件，Support/ 参数解析
│   │   ├── UITests/       XCUITest（LoomUITests）
│   │   ├── Packaging/     loomd 的 LaunchAgent plist、App 的 Sparkle 配置 Loom-Info.plist
│   │   ├── project.yml    XcodeGen 规格
│   │   └── LoomDesktop.xcodeproj
│   └── TestSupport/
│       ├── Fixtures/      假 Agent 可执行文件（codex、claude、opencode、acp-peer、terminal-agent）
│       └── RuntimeHost/   依赖 LoomCore 的故障注入宿主，供 p1/p2 验收脚本使用
├── scripts/               debug.sh 与 smoke / P0–P4 验收脚本
└── docs/                  架构、计划、调研
```

`Package.swift` 留在仓库根目录，`swift build`、`swift test` 与 CI 命令不需要额外参数。Xcode 工程通过本地包引用 `../..` 使用同一份 `LoomCore`。

## 构建产物

| 产物 | 来源 | 输出位置 |
| --- | --- | --- |
| `loom`、`loomd`、`LoomCoreTests` | `swift build` / `swift test` | `.build/debug/` |
| `Loom.app`（内含 `Contents/Library/LaunchServices/loomd`、`Contents/Helpers/loom` 与 plist） | `scripts/debug.sh build` 或 Xcode 的 Loom scheme | `.build/desktop/Build/Products/Debug/` |
| 发布包 `Loom-<版本>.dmg`、`.zip`、`appcast.xml` | `scripts/release.sh [--notarize]`：Release 通用二进制（arm64 + x86_64），由内到外以 Developer ID 和 Hardened Runtime 签名，可选公证装订，再生成 DMG 与 Sparkle 更新源；公开配置在 `scripts/release-config.sh` | `.build/release/dist/Loom-<版本>-<构建号>/` |
| `RuntimeHost` | 验收脚本内 `swift build --package-path src/TestSupport/RuntimeHost` | 该包自己的 `.build/` |

修改 `src/macOS/project.yml` 后在 `src/macOS/` 下运行 `xcodegen generate` 重新生成工程。
