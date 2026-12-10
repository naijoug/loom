# iOS 端规划（未实现）

目标：iPhone 上查看和继续 Mac 上的 Chat / Research，接收审批并作答，查看终端状态。Agent 仍只在 Mac 上运行；iOS 是 `loomd` 的又一个远程客户端。

## 现状的限制

- `loomd` 只监听 `/tmp/loom-<uid>/` 下的 Unix socket，同一台 Mac 之外无法连接。
- `LoomCore` 依赖 `LoomSystem`（fork、PTY、Unix socket）、SwiftTerm、`ServiceManagement` 和 `Process`，只能为 macOS 编译。
- 协议参数是 `[String: String]`，返回值是未声明类型的 JSON，客户端与服务端共用 `LoomCore` 中的类型才能解码。

## 目录安排

```
src/
├── Core/
│   ├── LoomProtocol/   新增：跨平台（macOS + iOS）的线协议类型与客户端，无系统依赖
│   ├── LoomSystem/     仅 macOS
│   └── LoomCore/       仅 macOS，依赖 LoomProtocol
├── macOS/              App、loomd、loom
└── iOS/                新增：iPhone App（独立 Xcode 工程或在 project.yml 中加 iOS target）
```

## 分步

1. **抽出协议层**：把 `Project`、`Conversation`、`Turn`、`RunEvent`、`SequencedEvent`、`PermissionRequest`、`TerminalInfo` 等公开数据类型和 JSON-RPC 编解码移入 `LoomProtocol`，声明 `platforms: [.macOS(.v14), .iOS(.v17)]`。`LoomCore` 重新导出它，macOS 客户端不受影响。
2. **传输抽象**：`DaemonClient` 的连接拆成接口，Unix socket 与网络连接各一个实现；握手、一连接一请求、`run.subscribe` 游标长轮询保持不变，后者天然适合移动网络断线重连。
3. **`loomd` 远程监听**：默认关闭，在设置中开启后监听局域网端口并用 Bonjour 广播。必须加密并配对：首次在 Mac 上显示配对码或二维码，iOS 保存设备凭据；`loomd` 按设备授予能力（只读、审批、发消息、终端），可在 Mac 上撤销。
4. **iOS App**：会话列表、回合阅读、发送、审批卡片；终端先只读。
5. **局域网外访问**（可选）：经用户自己的中继或 Tailscale 一类的网络，不在 `loomd` 中内置公网服务。

## 需要先定的问题

- 远程连接的加密与配对方式（TLS + 证书固定，或基于配对码的 Noise / PAKE）。
- iOS 上的 Chat 是否允许「全部授权」档位。
- iOS 审批是否需要推送通知（需要 APNs 和服务端组件），还是只在 App 打开时拉取。
