# PhoneClaw

[kellyvv/PhoneClaw](https://github.com/kellyvv/PhoneClaw) @ [`31bf61d`](https://github.com/kellyvv/PhoneClaw/tree/31bf61d3219f597f62b7672f94475148bca5de19)（2026-12-10）· 1.3k ★ · Swift · Apache-2.0 · 最近推送 2026-08-06

> **初查记录（2026-12-10）**　只读了 README（含更新记录）。星数排名靠后，因为它是与 Loom 同技术栈的 Swift 原生项目，并且有「iPhone 配对 Mac 使用 Mac 上 CLI」的功能，所以补入详细调研。

## 定位

把手机变成本地 AI Agent runtime：在 iPhone 上用 LiteRT 运行 Gemma 4 E2B / E4B，用 MiniCPM-V 4.6 做多模态，通过原生技能操作日历、提醒事项、通讯录、剪贴板和健康数据，离线也能用。已上 TestFlight。[README.md](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/README.md)

## 功能全景与技术架构

**iPhone 输入 → 本地模型与技能路由 → 系统工具或已配对的 Mac → 结果**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 首次启动 | 设备先下载合适的模型，受设备内存和推理能力限制。模型准备和技能权限分别管理，即使完成离线推理配置，读取日历仍要获得系统允许。 | [项目说明](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/README.md) · [ON_DEVICE_GEMMA](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/Docs/ON_DEVICE_GEMMA.md) |
| 输入与互动 | 普通文本、语音和相机输入进入不同采集路径。连续 LIVE 场景还要管理采集状态与模型响应。小组件、快捷指令和实时活动提供快速进入或查看进度的入口。 | [项目说明](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/README.md) |
| 技能 | `SKILL.md` 包含说明、元数据、示例和允许的工具。模型先路由到技能，再由原生实现操作联系人、日程、健康等资源。配置允许某工具不代表系统已经授权。 | [SKILL_SYSTEM](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/Docs/SKILL_SYSTEM.md) · [ON_DEVICE_GEMMA](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/Docs/ON_DEVICE_GEMMA.md) |
| 多步任务 | 信息不足时先澄清对象及时间，再调用相关工具并组织结果。权限清单属于设计材料，不能把系统存在的所有接口都算作已经交付的技能。 | [SKILL_SYSTEM](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/Docs/SKILL_SYSTEM.md) · [iphone_agent_permissions_phase1](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/Docs/iphone_agent_permissions_phase1.md) |
| 远程推理 | 发现并配对 Mac 后需显式选择远程来源。选择 Mac 本地模型与选择联网 CLI 有不同的数据去向。设备撤销后需重新建立许可。 | [项目说明](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/README.md) |

### 运行路径与状态归属

模型下载器、推理引擎、技能注册表和 LIVE 控制器分开实现。Mac 侧 App 提供批准界面，Gateway 处理设备和鉴权，Provider 层列出可用模型。手机继续持有交互与技能入口，模型调用位置可以变化。

**源码入口**　[Mac批准界面](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/MacGateway/Sources/PhoneClawGateway/GatewayApp.swift) · [配对处理](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/LLM/Backends/Remote/MacGateway.swift) · [模型列表](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/LLM/Backends/Remote/GatewayProviders.swift) · [推理管理](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/LLM/LLMEngine.swift) · [技能目录](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/Skills/SkillRegistry.swift) · [模型下载](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/LLM/MLX/Installation/ModelDownloader.swift) · [实时交互](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/Live/Core/LiveModeEngine.swift)

## 发现 Mac、允许设备、选用模型

Mac 广播服务，手机在局域网发现后发起配对。用户在 Mac 端答复，再到手机选择 Mac 上的模型。发现设备和真正把请求发往这台机器之间有两次明确选择。

Mac 应用给网关注入人工批准回调。共享处理器收到配对请求后调用它，拒绝时返回 403。设备有稳定标识，令牌另存钥匙串并可撤销。共享实现未提供回调时有不同的默认分支，不能把应用接线外推到所有嵌入方式。

**Loom 验收建议**　测试仅发现、拒绝配对、已配对但仍选本机、撤销后重连。发送前标明请求在哪台设备运行，以及使用该 CLI 是否还会访问上游。

文档与实现　[README.md](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/README.md) · [GatewayApp.swift L577](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/MacGateway/Sources/PhoneClawGateway/GatewayApp.swift#L577) · [MacGateway.swift L257](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/LLM/Backends/Remote/MacGateway.swift#L257) · [MacGateway.swift L442](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/LLM/Backends/Remote/MacGateway.swift#L442)

[检索该产品的文档](../sources.html#p22) · [按功能对照](../README.md)

## 底层

| 底层 | 实现 |
|---|---|
| U1 客户端 | SwiftUI iOS App；LiveLand（灵动岛）；主屏、锁屏、控制中心小组件；快捷指令 |
| U3 Agent loop | 自研：技能路由、工具调用链、上下文追问、多步任务 |
| U4 模型 | 端侧模型，可选 GPU 或 CPU 推理；MTP 推测解码（实验） |
| 远程推理 | **PhoneClaw Gateway Mac 客户端：在 Mac 上常驻，经 Bonjour 广播；iPhone 发现后在 Mac 上批准配对，再选用 Mac 上的 Ollama、Codex CLI 或 Antigravity CLI** |

## 功能

| 编码 | 本产品 | 说明 | 对 Loom |
|---|---|---|---|
| B4、B5 | ✓ | 原生移动技能：日历、提醒、通讯录、健康、翻译、网页搜索 | 不适用 |
| B8 | ✓ | 时间、标题、联系人不明确，或删除、批量操作时，先追问或确认 | 参考 |
| A17 | 部分 | 经 Mac Gateway 使用 Codex CLI 推理 | 参考 |
| A23、A24 | ✓ | iPhone App；健康数据区间报告（步数、心率、睡眠、HRV 等） | 不适用 |
| A25 | ✓ | LIVE 模式：语音、实时相机识别 | 不适用 |
| A36 | ✓ | Bonjour 发现 + Mac 端批准配对 | 可借鉴 |
| — | 任务进度阶段 | 「已收到 → 理解中 → 查询 / 执行中 → 准备结果 → 完成」 | 参考 |
| — | 模型下载 | 断点续传、后台下载、按网络自动选最快镜像 | 不适用 |

## 值得参考的实现

1. **Bonjour 发现 + Mac 端批准配对**：iPhone 在局域网发现 Mac，配对请求在 Mac 上确认，之后才可用 Mac 上的模型或 CLI。Loom 的 iOS 端与 loomd 配对可以采用同一流程，不需要账号和云中继。
2. **远程模型须显式选择**：README 强调只有用户主动配对并选择后才使用远程模型，并说明不同来源的数据去向。Loom iOS 端应同样说明「请求在你的 Mac 上执行」。
3. **灵动岛与小组件入口**：任务状态在灵动岛显示，适合 Loom iOS 端展示「Agent 正在工作 / 等待审批」。

## 不宜照搬

- 早期通过 Sideloadly 分发未签名 IPA，受侧载内存上限限制；Loom iOS 端应走正式签名。
