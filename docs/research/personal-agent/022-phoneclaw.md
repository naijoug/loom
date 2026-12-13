# PhoneClaw

[kellyvv/PhoneClaw](https://github.com/kellyvv/PhoneClaw) @ [`31bf61d`](https://github.com/kellyvv/PhoneClaw/tree/31bf61d3219f597f62b7672f94475148bca5de19)（2026-12-10）· 1.3k ★ · Swift · Apache-2.0 · 最近推送 2026-08-06

> **初查记录（2026-12-10）**　只读了 README（含更新记录）。星数排名靠后，因为它是与 Loom 同技术栈的 Swift 原生项目，并且有「iPhone 配对 Mac 使用 Mac 上 CLI」的功能，所以补入详细调研。

## 定位

把手机变成本地 AI Agent runtime：在 iPhone 上用 LiteRT 运行 Gemma 4 E2B / E4B，用 MiniCPM-V 4.6 做多模态，通过原生技能操作日历、提醒事项、通讯录、剪贴板和健康数据，离线也能用。已上 TestFlight。[README.md](https://github.com/kellyvv/PhoneClaw/blob/31bf61d3219f597f62b7672f94475148bca5de19/README.md)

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
