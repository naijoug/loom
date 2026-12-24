# 发布包与版本更新

状态：方案已定（2026-12-14）：Developer ID 签名 + 公证、GitHub Releases、Sparkle 2。T1、T3、T5 已在工作树实现（2026-12-15，见第 8 节）；T2、T4 已实现，本机更新测试通过，`0.1.0 (1)` 已公证并手动发布到 GitHub Releases（2026-12-17，见第 9 节）；T6（CI 自动发布）未开始。

## 1. 目标与验收

让别人（以及换了机器的自己）能下载一个 Loom 包，装好就能用，有新版时能知道并升级。App、`loomd`、`loom` 三者始终是同一版本。

验收：

1. 一条命令（本机或 CI）从干净的 checkout 产出 `Loom-<版本>.dmg`（或 zip）。在另一台没有开发环境的 Mac 上双击安装、首次打开不被 Gatekeeper 拦截（取决于决定 D1），并完成一次 Chat。
2. `Loom.app` 的「关于」、`loom --version`、`loom runtime info` 显示同一个版本号和构建号。
3. 发布新版后，旧版 App 在一天内提示有更新；按提示升级后，`loomd` 也换成新版本，且不打断进行中的回合（没有回合时立即切换，有回合时等回合结束）。
4. 关闭「自动检查更新」后，App 不发任何更新相关网络请求。

不做：Mac App Store 上架（沙盒与 `loomd`、PTY、子进程模型冲突）；Homebrew Cask（可在第一个公开版本后再加）；`loomd` 升级时保留进行中的回合和终端（[ADE 路线图阶段八](../2026-12-10/08:50-ade-roadmap.md#11-阶段八daemon-升级不中断大最后做)）。

## 2. 现状（已核实）

| 方面 | 现状 | 位置 |
| --- | --- | --- |
| 构建 | 只有 Debug：`scripts/debug.sh build` 调 `xcodebuild -configuration Debug`。没有 Release 脚本、DMG、公证 | [scripts/debug.sh](../../../scripts/debug.sh) |
| 签名 | 全工程 `CODE_SIGN_IDENTITY: "-"`（临时签名），没有 Team ID | [project.yml](../../../src/macOS/project.yml) |
| 版本号 | `project.yml` 没有 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`；编译出的 Info.plist 没有 `CFBundleShortVersionString`、`CFBundleVersion`。`loomd`、`loom` 无版本参数 | 编译产物 Info.plist |
| CI | GitHub Actions 只跑 `swift test`、验收脚本和 UI 测试，不产出安装包 | [.github/workflows/native.yml](../../../.github/workflows/native.yml) |
| loomd 随包 | `loomd` 拷进 `Contents/Library/LaunchServices/`；安装在 Applications 时用 `SMAppService.agent` 注册 LaunchAgent（`KeepAlive`）。临时签名时注册失败，回退为 App 直接启动 `loomd`（[安装版回退](../2026-12-10/05:20-installed-app-helper-fallback.md)） | `DaemonClient.startHelper`、`enableService`（[DaemonWire.swift](../../../src/Core/LoomCore/Daemon/DaemonWire.swift)）、[com.naijoug.loom.loomd.plist](../../../src/macOS/Packaging/com.naijoug.loom.loomd.plist) |
| 版本握手 | `hello` 只交换 `major: "1"`、`profile`、`frameLimit`、`capabilities`；不交换构建版本。App 升级后若旧 `loomd` 仍在运行，新 App 会连上旧 `loomd`，只靠能力协商降级 | `DaemonHost` hello（[DaemonServer.swift](../../../src/Core/LoomCore/Daemon/DaemonServer.swift)） |
| CLI | `loom` 由 SwiftPM（`swift build`）和 Xcode 的 `LoomCommand` 目标构建，不随 App 打包，也没有安装到 PATH 的入口。独立 CLI 在自身目录找 `loomd` | [Package.swift](../../../Package.swift)、`startHelper` 候选路径 |
| 更新 | 没有 Sparkle、appcast 或任何版本检查 | — |
| 仓库 | `origin` 为 GitHub `naijoug/loom`；是否公开、Release 页是否可匿名访问未核实 | `git remote -v` |

## 3. 需要你决定的事

| 编号 | 问题 | 选项 | 建议 |
| --- | --- | --- | --- |
| D1 | 签名 | a. Developer ID 签名 + 公证（需要付费 Apple Developer 账号）；b. 继续临时签名，只给自己或熟人用 | **a**。b 的包下载后会被 Gatekeeper 拦截，要右键打开或去隔离属性；`SMAppService` 也注册不了，只能走回退路径，`loomd` 不会随登录启动 |
| D2 | 分发位置 | a. GitHub Releases；b. 自己的服务器或对象存储 | **a**。免费、带版本页，CI 可直接上传。前提是仓库公开，或者另建一个公开的发布仓库 |
| D3 | 更新方式 | a. Sparkle 2：下载、校验签名、替换 App 并重启；b. 轻量检查：每天查一次最新版本，有新版时显示横幅，点击打开下载页 | 选 D1=a 时用 **a**；选 D1=b 时用 **b**（未公证的包即使 Sparkle 装好，也可能仍被拦截，需实测） |

**已决定（2026-12-14）**：D1=a、D3=a。D2 未单独回答，按建议取 a（GitHub Releases）。下文标「D1=b」「D3=b」的段落作为备选保留，不实施。

**签名身份（2026-12-17 决定）**：与 DiskHog 共用本机钥匙串已配置的 Developer ID Application 身份（`<Developer ID Team> (<TEAM_ID>)`，`DEVELOPMENT_TEAM` 由环境变量、`~/.config/naijoug/apple-release.env` 或钥匙串自动解析）。这是团队名义的身份，`~/Workspace/naijoug/AGENTS.md` 默认按个人项目处理账号，此处是你对本项目的明确选择，作为例外记录。

实施前还需要你本人准备（涉及账号，按 `~/Workspace/naijoug/AGENTS.md` 执行，不由 Agent 代办）：

1. ~~Apple Developer Program 会员，以及 Team ID。~~ 已具备：本机钥匙串已配置对应 Developer ID Team（`<TEAM_ID>`）。
2. ~~在本机钥匙串创建「Developer ID Application」证书~~ 本机已有；CI 用时另导出 .p12。
3. 公证凭据：App Store Connect API key（推荐），或 Apple ID + App 专用密码，用 `xcrun notarytool store-credentials` 存进钥匙串，并在 `~/.config/naijoug/apple-release.env`（或 `$APPLE_RELEASE_CONFIG`）中配置 `NOTARY_PROFILE`。
4. 确认 `naijoug/loom` 是否公开。若不公开，appcast 和下载包需放到一个公开的发布仓库或 GitHub Pages，`SUFeedURL` 随之改变。

**参考实现（2026-12-16 核实）**：同一作者的 DiskHog（`~/Workspace/naijoug/diskhog`）已按同一方案发布到 1.3.0。

- `/Applications/DiskHog.app` 由本机钥匙串配置的 Developer ID Application 身份（`<Developer ID Team> (<TEAM_ID>)`）签名，开启 Hardened Runtime。`spctl` 结果为 Notarized Developer ID，公证票据已装订。
- 本机钥匙串已有这张 Developer ID 证书。Loom 已决定使用同一身份，上面第 1、2 项已经具备。
- 更新用 Sparkle：`SUFeedURL` 指向 `https://github.com/naijoug/diskhog/releases/latest/download/appcast.xml`，`SURequireSignedFeed`、`SUVerifyUpdateBeforeExtraction` 开启，每 6 小时检查一次，不自动安装（`SUAllowsAutomaticUpdates` 为 false）。EdDSA 私钥在钥匙串里，账户名 `com.diskhog.DiskHog`；Loom 需要另生成一把（建议账户 `com.naijoug.loom.native`），不与 DiskHog 共用。
- 脚本可直接借用：`release-config.sh`（只放公开配置，凭据都在钥匙串）、`build-release.sh`（构建时关闭 Xcode 签名，之后由脚本统一签名）、`sign-sparkle.sh`（按由内到外的顺序签 Sparkle 的 XPC、Autoupdate、Updater.app，不用 `--deep`）、`notarize-and-staple.sh`（先提交再等待，保存提交 ID 以便中断后查询）、`prepare-updates.sh`（核对公钥与 feed、要求 arm64 + x86_64 通用二进制、`generate_appcast` 并校验签名）、`release-assets.py`（上传为 GitHub 草稿）。Loom 还要对内嵌的 `loomd`、`loom` 按同样方式签名。
- 公证 Profile 名（`<NOTARY_PROFILE>`）统一由仓库外共享文件 `~/.config/naijoug/apple-release.env`（或 `$APPLE_RELEASE_CONFIG` / 进程环境变量）提供；是否仍然有效，要运行 `xcrun notarytool history --keychain-profile "$NOTARY_PROFILE"` 才能确认；该命令会连接 Apple，由你执行。

不依赖账号、可以先做的：T1、T3、T5 全部；T2 的脚本和 `project.yml` Release 配置（先用临时签名跑通，拿到证书后切换）；T4 的 Sparkle 集成与本机 appcast 测试（EdDSA 密钥本机生成即可）。T6 和真实公证放在账号就绪之后。

## 4. 任务

依赖顺序：T1 → T2 → T3 →（T4、T5 可并行）→ T6 → T7。

### T1 单一版本号

- **结果**：版本只在一处维护，App、`loomd`、`loom` 读同一值。
- **做法**：
  - 新增 `VERSION` 文件（如 `0.1.0`），构建号取 `git rev-list --count HEAD`。
  - `project.yml` 设 `MARKETING_VERSION`、`CURRENT_PROJECT_VERSION`，由发布脚本从 `VERSION` 写入（或 xcconfig 引用）。
  - LoomCore 新增 `LoomVersion`（`marketing`、`build`）。SwiftPM 不读 Info.plist，因此由脚本生成 `LoomVersion.swift`，或 `loomd`、`loom` 在包内时从 App 的 Info.plist 读、独立构建时显示 `dev`。前者简单可靠，推荐。
  - `loom --version`、`loomd --version`；`hello` 增加 `version`、`build` 字段（只加字段，`major` 不变，旧客户端忽略）；`loom runtime info` 显示两端版本。
  - App 的「关于 Loom」面板显示版本。
- **验证**：单测检查 `LoomVersion` 与 `VERSION` 一致；`loom --version` 与 Info.plist 相同；旧 CLI 连新 `loomd` 仍可用。

### T2 Release 构建与打包脚本

- **结果**：`scripts/release.sh` 产出签名、公证、装订后的 `dist/Loom-<版本>.dmg` 和 `.zip`（Sparkle 用 zip 或 dmg 均可）。
- **做法**：
  - `xcodebuild archive -configuration Release`，`-exportArchive` 用 `developer-id` 方式导出。
  - `project.yml` 的 Release 配置：签名身份 Developer ID Application、`DEVELOPMENT_TEAM`、Hardened Runtime（`ENABLE_HARDENED_RUNTIME: YES`）。内嵌的 `loomd`、`loom` 也要以同一身份加 Hardened Runtime 签名（「Embed loomd」脚本只用 `ditto` 拷贝，签名靠 Xcode 的嵌入签名或脚本里显式 `codesign`，需核实）。
  - Hardened Runtime 下检查权限：`loomd` 启动 Agent 子进程、PTY、读写用户项目，一般不需要额外 entitlement；若某个 Agent 需要 JIT 或加载未签名库，再按需加（风险见第 5 节）。
  - `xcrun notarytool submit --wait`，然后 `xcrun stapler staple`。DMG 用 `hdiutil` 生成，不引入第三方工具。
  - Debug 构建和 `scripts/debug.sh` 保持临时签名不变。
- **D1=b 时**：跳过公证，Release 仍为临时签名；README 写明首次打开方法。
- **验证**：`spctl -a -vv Loom.app` 显示 Notarized Developer ID；`codesign --verify --deep --strict`；在干净用户账号上安装并打开，`SMAppService` 状态为 enabled，`loomd` 由 launchd 启动。

### T3 随包 CLI

- **结果**：用户从 App 一键安装 `loom` 命令，CLI 随 App 一起升级。
- **做法**：
  - `loom` 拷进 `Contents/Helpers/loom`（或 `Contents/MacOS/`），与 `loomd` 同样签名。
  - 设置页加「安装命令行工具」：在 `~/.local/bin`（无需管理员）或 `/usr/local/bin`（需授权）建符号链接，指向包内 `loom`。符号链接让 CLI 随 App 升级，不必单独更新。
  - `startHelper` 用 `executableURL` 找同目录 `loomd`，经符号链接调用时要先解析真实路径（`resolvingSymlinksInPath`），否则找不到包内 `loomd`。
- **验证**：经符号链接运行 `loom runtime info` 连上 App 的 `loomd`；升级 App 后 `loom --version` 自动变成新版本。

### T4 更新检查与安装（Sparkle）

- **结果**：App 每天自动检查一次，也可在菜单「检查更新…」手动检查；用户确认后下载、校验、替换、重启。
- **做法**：
  - 通过 SwiftPM 引入 Sparkle 2，仅链接到 App 目标（`project.yml` packages）。`loomd`、CLI 不依赖它。
  - 生成 EdDSA 密钥：私钥只存在发布机钥匙串或 CI secret，公钥写入 Info.plist 的 `SUPublicEDKey`。`SUFeedURL` 指向 GitHub Releases 上的 `appcast.xml`（或 GitHub Pages）。
  - 菜单「Loom → 检查更新…」；设置页「自动检查更新」开关（默认开，`SUEnableAutomaticChecks`）。不发送系统信息（`SUEnableSystemProfiling` 关）。
  - 发布脚本用 Sparkle 的 `generate_appcast` 为新包签名并更新 appcast。
- **D3=b 时**：不引入 Sparkle。`UpdateChecker` 每 24 小时请求一次 `https://api.github.com/repos/<owner>/<repo>/releases/latest`，比较 `tag_name` 与 `LoomVersion`；有新版时在侧栏底部显示「新版本 x.y.z」，点击用浏览器打开 Release 页。请求不带任何用户数据，失败静默重试。
- **验证**：本机起一个临时 appcast（`python3 -m http.server`）指向更高版本的测试包，确认提示、下载、校验失败时拒绝安装（改坏签名）、成功后重启为新版本；关闭开关后用网络日志确认没有请求。

### T5 升级后切换 loomd

- **结果**：App 升级后，后台的旧 `loomd` 在安全时刻退出，launchd（或 App 的回退启动）换上包内新版本。
- **做法**：
  - 依赖 T1 的 `hello.build`。App 连上后若 `loomd` 构建号小于自己，调用新 RPC `runtime.restartWhenIdle`。
  - `loomd` 收到后不再接新回合：新请求返回「正在升级后台服务」，App 稍后重试；所有回合结束、没有待答审批后退出。终端会被结束，因此有打开的终端时 App 先提示「升级会关闭 N 个终端」，由用户选择现在重启或稍后。
  - 有 LaunchAgent 时由 launchd（`KeepAlive`）按包内新路径重启；回退路径下由 App 重新启动。
  - 旧 App 连新 `loomd`（降级安装）时不触发重启，只在设置页提示版本不一致。
  - Sparkle 替换 App 时 `loomd` 的可执行文件被换掉，已在运行的旧进程不受影响，因此必须靠这一步收尾。
- **验证**：集成测试用两个构建号的 `loomd` 模拟：旧 `loomd` 有运行中回合时不退出，回合结束后退出，新进程 `hello.build` 为新值；无回合时 2 秒内完成切换。

### T6 CI 发布流程

- **结果**：推送 `v*` tag 后，CI 自动构建、签名、公证、上传 Release 并更新 appcast。
- **做法**：
  - 新 workflow `release.yml`，在 `macos-15` 运行器上执行 `scripts/release.sh`。
  - 证书（.p12）、公证凭据（App Store Connect API key）、Sparkle 私钥都放 GitHub Actions secrets，运行时导入临时钥匙串，用完删除。
  - `gh release create` 上传 dmg、zip 和 `appcast.xml`，Release 说明取 tag 注释或 `CHANGELOG.md`。
  - 这一步涉及外部账号，操作前按 `~/Workspace/naijoug/AGENTS.md` 执行；首次配置 secrets 由你本人在 GitHub 网页完成。
- **验证**：先推 `v0.0.1-rc1` 预发布 tag 跑通全流程，下载 Release 包在干净账号上安装并从更旧的测试版升级。

### T7 文档

- 架构：`docs/architecture/macos-app.md`（更新、关于、命令行工具安装）、`runtime.md`（`hello` 新字段、`runtime.restartWhenIdle`）、`data.md`（更新开关存放位置）。
- 新增 `docs/release.md`：发布步骤、密钥存放、回滚办法、首次安装说明。
- 本索引记录实施状态。

## 5. 风险

- **Hardened Runtime 与子进程**：Agent CLI 是用户自装的未签名程序，由 `loomd` 启动。启动它们不受 Hardened Runtime 限制，但若 `loomd` 需要 `DYLD_*` 环境变量或注入，就会失效。需在公证后的包里实测 Codex、Claude Code、OpenCode 和 ACP。
- **launchd 与 Sparkle 替换时序**：替换 App 时 LaunchAgent 记录指向的路径不变，但 BTM 可能因签名变化要求重新批准登录项。需用两个真实签名版本实测，必要时升级后重新 `register()`。
- **私钥泄露**：EdDSA 私钥一旦泄露，攻击者可推送恶意更新。只放 CI secret 和本人钥匙串，不进仓库；Release 前在 `.gitignore` 加 `dist/`、`*.p12`、`*.key`。
- **版本漂移**：`swift build` 出来的开发版 CLI 连上已安装的正式版 `loomd`。T1 的 `runtime info` 会显示两端版本；只在 `major` 不同时拒绝连接（现状）。
- **网络与隐私**：更新检查是 Loom 唯一主动联网的功能，必须可关闭，并在设置页写明请求的地址。

## 6. 回滚

- App：Sparkle 不支持自动降级；从 Releases 下载旧版覆盖安装即可。T5 规定新 App 不会让新 `loomd` 降级，旧 App 连新 `loomd` 仍按 `major` 兼容。
- 数据：资料库迁移只增不删（`Store` 现有约定）。如果某版本加了迁移，旧版本打开新库的兼容性要在该版本的计划里单独说明。
- 坏版本：从 appcast 删除该条目并重发上一版本号更高的修复版；Release 页标记为 pre-release。

## 7. 估算

T1 小、T2 中（签名与公证首次配置最耗时）、T3 小、T4 中、T5 中、T6 中、T7 小。D1=b + D3=b 的组合可以去掉公证和 Sparkle，T2、T4 都变小，约减一半工作量。

## 8. 实施记录（2026-12-15，T1、T3、T5）

已实现并提交。

- **T1**：`VERSION`（`0.1.0`）、[LoomVersion.swift](../../../src/Core/LoomCore/Release/LoomVersion.swift)（`0.1.0 (1)`）、`project.yml` 的 `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION`；`scripts/set-version.sh VERSION [BUILD]` 一次改写三处并重新生成工程。`loom --version`、`loomd --version`；`hello` 与 `runtime.info` 返回 `version`、`build`；`loom runtime info` 加 `client` 字段。「关于 Loom」由 Info.plist 自动显示版本。
- **T3**：`project.yml` 新增「Embed loom CLI」，把 `loom` 拷进 `Contents/Helpers/loom`。设置页「版本与命令行」可安装、移除或改指向 `~/.local/bin/loom` 符号链接（[CommandLineInstaller.swift](../../../src/Core/LoomCore/Release/CommandLineInstaller.swift)）。`startHelper` 先解析符号链接再找 `loomd`。
- **T5**：新 RPC `runtime.restartWhenIdle` 与能力 `restartWhenIdle`（[DaemonHost+Restart.swift](../../../src/Core/LoomCore/Daemon/DaemonHost+Restart.swift)）；CLI `loom runtime restart [--close-terminals]`。App 在连上新实例时比较版本并发起切换（`Workspace+Runtime.swift`）。

与计划的差异：

- 构建号没有取 `git rev-list --count`，而是写在 `LoomVersion.swift` 里由 `set-version.sh` 递增：SwiftPM 构建无法在编译时注入，写死在源码里最可靠。
- `loomd` 在等待期间不拒绝新回合（计划写的是拒绝）：拒绝会让正在用的人看到报错。代价是持续有回合时切换会一直推迟。
- 不报告版本的旧 `loomd` 无法自行退出，设置页加了「重启后台服务」，空闲时发 SIGTERM。

验证：

- `swift test` 84 项、1 项跳过、0 失败；`swift build`、`scripts/debug.sh build` 通过。新增 [RuntimeRestartTests](../../../src/Core/Tests/RuntimeRestartTests.swift)：三处版本一致、版本比较、链接只动自己的符号链接、旧 `loomd` 等运行中和排队回合都完成后才以 0 退出且两轮都是 completed、空闲时一秒内退出。
- `scripts/set-version.sh 0.1.1 5` 后三处与 pbxproj 都更新，再改回 `0.1.0 1`。
- 包内有 `Contents/Helpers/loom`，Info.plist 为 `0.1.0`/`1`。经临时目录里的符号链接运行包内 `loom`，拉起的是同一包里的 `loomd`；`loom runtime restart` 后该进程退出。
- 真实切换（临时 `LOOM_DATA_DIR`）：先运行版本改为 `0.0.9 (0)` 的旧 `loomd`，再打开 App，旧进程退出，App 拉起包内 `0.1.0 (1)`，设置页显示「与应用版本一致」。首次验证发现 App 仍显示旧版本：新 `loomd` 在同一次请求里被拉起，App 没有经历断线，因此改为按实例 ID 判断重连。截图在 `.designs/release-2026-12-15/`。
- 为避开已安装的 `/Applications/Loom.app`（同一 bundle ID），界面验收用改了 bundle ID 的临时构建。

未验证：

- 设置页「安装」按钮没有在真实主目录点击（`~/.local/bin` 已有用户的其它工具）；逻辑由单测在临时目录覆盖。
- 有存活终端时的「关闭终端并切换」，以及 launchd（`KeepAlive`）重启路径：本机构建为临时签名，走的是 App 直接启动的回退路径。需在 T2 正式签名后验证。
- 旧 `loomd` 的「重启后台服务」（SIGTERM）路径没有实测。


## 9. 实施记录（2026-12-17，T2、T4）

已实现并提交（`b546178`）。`0.1.0 (1)` 已签名、公证并 staple，已手动发布为 [v0.1.0](https://github.com/naijoug/loom/releases/tag/v0.1.0)。

- **T4**：`project.yml` 引入 Sparkle `2.10.0`（与 DiskHog 一致，`exactVersion`）。新增 [Loom-Info.plist](../../../src/macOS/Packaging/Loom-Info.plist)：`SUFeedURL` 取构建设置 `LOOM_UPDATE_FEED`（Release 为 `https://github.com/naijoug/loom/releases/latest/download/appcast.xml`，Debug 为空），`SUPublicEDKey`、`SURequireSignedFeed`、`SUVerifyUpdateBeforeExtraction`，每天自动检查，不静默安装，不上报系统信息。EdDSA 私钥在登录钥匙串（账户 `com.naijoug.loom.native`），不进仓库。[Updater.swift](../../../src/macOS/App/State/Updater.swift) 校验 Info.plist 配置（https，或本机 http；32 字节公钥），配置不全时不启动 Sparkle。菜单「Loom › 检查更新…」；设置「通用」新增「更新」行：自动检查开关、检查更新按钮、上次检查时间。
- **T2**：[release.sh](../../../scripts/release.sh) 与 [release-config.sh](../../../scripts/release-config.sh)。检查 `VERSION`/`project.yml`/`LoomVersion.swift` 一致 → Release 通用二进制构建（不签名）→ 由内向外签名（Sparkle 的 XPC、`Autoupdate`、`Updater.app`、框架、`loomd`、`loom`、App；Hardened Runtime + 时间戳，不用 `--deep`）→ 校验团队、时间戳、runtime、无 `get-task-allow`、双架构、两个工具能输出版本 → 可选 `--notarize`（提交、保存回执、staple、校验）→ zip、DMG（签名，可选公证）→ `generate_appcast` 与 `sign_update --verify` → `SHA256SUMS`、`release-metadata.txt`。输出在 `.build/release/dist/Loom-<版本>-<构建号>/`。`--feed`、`--download-prefix`、`--bundle-id`、`--out` 仅供测试，不能与 `--notarize` 同用。

与计划的差异：

- 没有用 `xcodebuild archive` + `-exportArchive`：改为构建后手动由内向外签名，与 DiskHog 的做法一致，签名范围和 Sparkle 内部组件的处理更可控。
- 签名身份沿用本机钥匙串配置的 Developer ID Application（`<TEAM_ID>`），见第 3 节「签名身份」；脚本不硬编码团队名或 Team ID，支持环境变量、`~/.config/naijoug/apple-release.env` 或钥匙串自动解析。
- Debug 构建不配置 feed，不检查也不安装更新。

验证：

- `swift test` 107 项、1 项跳过、0 失败；`swift build`、`scripts/debug.sh build` 通过。
- 测试发布（改 bundle ID 为 `com.naijoug.loom.native.updatetest`，feed 指向 `http://127.0.0.1:8765`）：`0.1.0 (1)` 与 `0.1.1 (2)` 两次 `release.sh` 都通过全部签名校验，DMG、zip、appcast 生成。之后版本已改回 `0.1.0 (1)`。
- 真实更新：解压 `0.1.0` 运行，菜单「检查更新…」弹出「Loom 0.1.1 is now available」，安装后下载 zip、校验通过、重启。磁盘上的包为 `0.1.1 (2)`，团队 ID 与签发身份一致（`<TEAM_ID>`）；设置页显示 `0.1.1 (2)`、上次检查时间。截图在 `.designs/release-2026-12-17/`。
- 篡改：给 zip 追加一个字节后 `sign_update --verify` 失败。
- 未公证的测试包被 Gatekeeper 拒绝（`Unnotarized Developer ID`），符合预期。
- 公证（2026-12-17）：共享公证配置 `<NOTARY_PROFILE>` 可用（`notarytool history` 成功）。`scripts/release.sh --notarize` 退出 0，App（提交 `8337cb80-6eac-4ac4-b3a2-3d6fc9fcb4d1`）与 DMG（`7143270c-9bf8-4b79-ae09-539ac1a660aa`）均为 Accepted，回执在输出目录 `notary/`。另行核对：DMG 内与 zip 内的 `Loom.app`、DMG 本身，`spctl` 都是 `accepted`、`source=Notarized Developer ID`，`stapler validate` 通过；appcast 为 `0.1.0`/`1`，下载地址 `https://github.com/naijoug/loom/releases/download/v0.1.0/Loom-0.1.0.zip`，带 EdDSA 签名；`SHA256SUMS` 校验通过。构建开始于 `b546178` 提交前，那时这些改动还未提交，所以 `release-metadata.txt` 记的是 `commit=ff0a003`、`dirty=yes`；构建所用源码与 `b546178` 一致（之后才出现的 LoomCore 改动不在包内）。
- 发布 v0.1.0（2026-12-17，账号 `naijoug`，仓库 `naijoug/loom`，公开）：推送 `main` 到 `6c4ce68`，附注标签 `v0.1.0` 指向 `b546178`（公证包的源码），`gh release create --latest` 上传 DMG、zip、`appcast.xml`、`SHA256SUMS`，非草稿、非预发布。经公开地址下载核对：`releases/latest/download/appcast.xml` 与本地一致，`SHA256SUMS` 全部通过，zip 的 EdDSA 签名有效，加了隔离属性的 DMG 被 Gatekeeper 接受（`Notarized Developer ID`）。按你的选择删除了旧草稿 `Loom v0.1.2`（2026-10-17，Swift 重写前的 Tauri 包，未发布、无标签）。Release 说明只在 GitHub 页面上：没有 `docs/releases/0.1.0.md`，appcast 里不带说明。以后的版本把说明写进 `docs/releases/<版本>.md`，Sparkle 窗口才会显示。

未验证：

- 在另一台没有开发环境的 Mac 上从 DMG 安装并首次打开（验收 1）。
- 通过 Sparkle 界面安装被篡改的包（只用 `sign_update` 验证了签名会失败）。
- 关闭「自动检查」后用网络日志确认没有请求。
- Sparkle 重启后的 `loomd` 切换（T5）：Sparkle 重启 App 时不带启动时的环境变量，测试包丢了临时 `LOOM_DATA_DIR`，改连默认资料目录并拉起了新 `loomd`（已停掉，资料目录只有 `-shm` 被打开过）。临时目录里的旧 `loomd` 没有经历切换。需在 /Applications 里的正式签名包上验证。
- T6 的 CI 自动发布（本次为手动 `gh release create`）、launchd/SMAppService 路径。

## 10. 实施记录（2026-12-23，发布 v0.1.1）

`0.1.1 (2)` 已公证并发布为 [v0.1.1](https://github.com/naijoug/loom/releases/tag/v0.1.1)，包含 v0.1.0 之后的安全与稳定性修复（`6c4ce68`）。发布说明在 [docs/releases/0.1.1.md](../../releases/0.1.1.md)，已写入 appcast，Sparkle 更新窗口会显示。

- 发布前：`swift test` 112 项、1 项跳过、0 失败；`scripts/smoke.py` 与 P1–P4 离线验收通过。
- 公证：从干净的提交 `f0410d0` 运行 `scripts/release.sh --notarize`，App（提交 `111d3caa-0a41-4d48-bb64-bfd05c224209`）与 DMG（`04e15e7a-7f83-48c9-9e1e-8a587139fe9d`）均通过，`release-metadata.txt` 记为 `dirty=no`。签名团队与 Sparkle 公钥和 v0.1.0 一致。
- 发布：账号 `naijoug`，推送 `main` 与附注标签 `v0.1.1`（均为 `f0410d0`），手动 `gh release create --latest`。
- 经公开地址下载核对：appcast 与本地一致，`SHA256SUMS`、appcast 与 zip 的 EdDSA 签名、加了隔离属性的 DMG（`Notarized Developer ID`）均通过。

升级实测（2026-12-23，发布之后）：把官方 `0.1.0` 装进 /Applications，用「检查更新…」升级到 `0.1.1`（下载 15.9 MB，自动重启）。升级后 App 为 `0.1.1 (2)`，`codesign` 有效，`spctl` 为 `Notarized Developer ID`；`loomd` 随之切换到 0.1.1 build 2；数据库完整性检查通过，项目、会话、回合、bot 与任务数量不变。

实测发现的问题：`SMAppService` 的状态为 `.notFound` 时没有注册 LaunchAgent，安装版因此一直走 App 直接启动 `loomd` 的回退路径。`DaemonWire.swift` 已改为在 `.notRegistered` 与 `.notFound` 时都注册，随下一版发布。

未验证：修复后的 launchd/SMAppService 路径（需要签名安装版）；有回合或终端在运行时的 `loomd` 切换；第 9 节其余未验证项不变。

## 11. 实施记录（2026-12-23，发布 v0.1.2）

`0.1.2 (3)` 已公证并发布为 [v0.1.2](https://github.com/naijoug/loom/releases/tag/v0.1.2)，修复后台服务卡死，并加入计划、worktree、资料库与改动审阅。发布说明在 [docs/releases/0.1.2.md](../../releases/0.1.2.md)。

- 发布前：`swift test` 153 项、0 失败；`scripts/smoke.py` 与 P1–P4 离线验收通过。
- 升级演练（临时资料目录）：用官方 `0.1.1` 建立对话、研究和 Bot 任务，`loom runtime restart` 后由 `0.1.2` 接管；数据完整，任务与 worktree 可用。旧 `loomd` 仍在运行时，新命令会提示重启后台服务。Release 版 App 能打开这份数据。
- 公证：从干净的提交 `e321282` 运行 `scripts/release.sh --notarize`，App（提交 `2c20c274-7531-43c4-b0d6-c8ed4177ed2b`）与 DMG（`58b262ae-ed69-4c6a-a5ba-cb4958c2abc3`）均通过。
- 发布：账号 `naijoug`，推送 `main` 与附注标签 `v0.1.2`（均为 `e321282`），手动 `gh release create --latest`。
- 经公开地址下载核对：appcast 与本地一致，`SHA256SUMS`、appcast 与 zip 的 EdDSA 签名、加了隔离属性的 DMG 和解压后的 App（`Notarized Developer ID`）均通过。

升级实测（2026-12-23，发布之后）：/Applications 中的 `0.1.1 (2)` 经「检查更新…」下载、安装并重启为 `0.1.2 (3)`，签名与公证检查通过。真实资料的完整性正常，2 个项目、2 个对话、2 个回合、1 个 Bot 都在，对话和「计划」页能打开。

实测发现的问题（已在 `0.1.3` 修复，见第 12 节）：

- 重启后 App 显示「请在系统设置的登录项中允许 Loom 后重试。」。系统日志显示 LaunchAgent 登记成功，但 Loom 的后台项处于 `disallowed`，因此 `loomd` 没有由 launchd 启动。为何处于 `disallowed` 未查明（可能是曾在系统设置中关闭，也可能是系统默认）。
- `0.1.1` 在状态为 `.notFound` 时不登记，直接启动包内 `loomd`。`0.1.2` 会登记，遇到 `.requiresApproval` 就在 `DaemonClient.enableService` 抛错，不再退回直接启动。按代码，未获批准且没有其他 `loomd` 在运行时，安装版连不上后台服务。
- 这次 App 仍可用，是因为同时打开的 Debug 版先启动了它自带的 `0.1.2 (3)` `loomd`，安装版连到了它。

未验证：安装版自带的 `loomd` 在真实资料上接管；批准登录项之后的 launchd 启动；有回合或终端在运行时的 `loomd` 切换。`e321282` 的两次 CI（`main` 与标签）都没有分配到 macOS runner，测试未在 CI 上运行。

## 12. 实施记录（2026-12-23，发布 v0.1.3）

`0.1.3 (4)` 已公证并发布为 [v0.1.3](https://github.com/naijoug/loom/releases/tag/v0.1.3)，修复第 11 节实测发现的后台服务启动问题。发布说明在 [docs/releases/0.1.3.md](../../releases/0.1.3.md)。

- `BackgroundService.enable()` 只在状态为 `.enabled` 时交给 launchd；`.requiresApproval` 与注册失败一样，由客户端直接启动包内 `loomd`。
- launchd 启动的 `loomd` 遇到已有实例时等待并接管，不再反复退出重启。
- 设置页在未获允许时显示「开机后自动运行」一行，可打开系统的登录项设置。
- 测试：`swift test` 154 项、0 失败；新增用例用真实 `loomd` 覆盖「登录项被阻止 → 直接启动 → 获允许后接管」，登录项状态为模拟。`scripts/smoke.py` 与 P1–P4 离线验收通过。
- 升级演练（临时资料目录）：官方 `0.1.2` 建立任务，`loom runtime restart` 后由公证后的 `0.1.3` 接管，任务仍在，数据库完整。
- 公证：从干净的提交 `8a379a1` 运行 `scripts/release.sh --notarize`，App（提交 `d240b0a3-c1fe-4641-939e-cdf8720efe32`）与 DMG（`a22b7b2d-edff-4c42-93cf-49929adfc055`）均通过。
- 发布：账号 `naijoug`，推送 `main` 与附注标签 `v0.1.3`（均为 `8a379a1`），手动 `gh release create --latest`。
- 经公开地址下载核对：appcast 与本地一致，`SHA256SUMS`、appcast 与 zip 的 EdDSA 签名、加了隔离属性的 DMG 和解压后的 App（`Notarized Developer ID`）均通过。
- `0.1.2` 问题的实际影响：18:26 Debug 版退出，它启动的 `loomd` 也同时停止，安装版 `0.1.2` 此后一直显示「正在重新连接…」和登录项提示，无法启动自己的后台服务；当时有一个 Codex 回合正在运行。资料库完整性正常。

`0.1.2` → `0.1.3` 更新实测（2026-12-23 20:39，`/Applications` 中的正式版，经「检查更新…」）：

- 更新前后 macOS 对该登录项的判定都是「未允许」（后台任务日志 `disallowed`，launchd 中没有该服务）。`0.1.3` 重启后直接拉起包内 `loomd`，App 与服务同为 `0.1.3 (4)`，签名与公证有效。
- 项目、对话、Bot、任务数量不变，资料库完整性正常。之前停在「运行中」的回合变为「已中断」，可重试。
- 设置 → 通用显示「macOS 未允许，Loom 仍可正常使用…」与「打开登录项设置」。

未验证：用户允许登录项后，由 launchd 在真实安装版上接管。

构建号改为日期时间（2026-12-23）：`scripts/set-version.sh` 默认取当时的本地时间 `YYMMDDHHmm`（如 `2612232040`），取代第 8 节的递增序号；格式无效或不大于当前值时拒绝。源码已从 `0.1.3 (4)` 改为 `0.1.3 (2612232042)`，已发布的 `0.1.3` 仍是构建 4，下一个发布版起生效。

CI 发现的问题（2026-12-24，已在源码修复，尚未发布）：`v0.1.3` 与 `main` 的 macOS 15 CI 都在 `testHeadWithoutRunningGit` 卡住约 11 分钟后崩溃。[Worktrees.swift](../../../src/Core/LoomCore/Projects/Worktrees.swift) 的 `GitHead.read` 从非 Git 文件夹逐级向上查找，旧版 Foundation 中 `/` 的上一级是 `/..`，循环无法结束。`0.1.2`、`0.1.3` 都包含这段代码，在 macOS 15 上添加非 Git 项目可能触发。现改为上一级路径没有变短就停止。

- 本机以旧 SDK 标记的程序复现了「`/` 的上一级是 `/..`」，但路径没有继续变长，未能复现无限循环；修复在新旧两种行为下均正确返回。
- 推送 `c3410a9` 后 macOS 15 CI（运行 `51583417025`）确认：154 项单元测试与五个验收脚本通过，原先卡死的用例 0.8 秒通过。
- 首次跑到的 Xcode UI 测试有一项失败：`testTerminalWindowReattachesToSameProcess` 用 `app.buttons["结束"]` 选中了触控栏上的同名按钮，无法点击。改为只在对话框（窗口的 sheet）内查找；已在后台测试窗口中确认按钮位于该 sheet，点击后进程结束。完整 UI 测试待 CI 确认。
