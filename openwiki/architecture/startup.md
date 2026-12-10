---
type: architecture
title: 从启动页到桌面命令
description: 定位 WebView 启动握手、React 导航和 Tauri 命令注册，判断启动失败或页面切换问题应从哪一层查起。
tags: [startup, tauri, react, navigation]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-03T09:53:01.100Z
sources:
  - id: openwiki-source-651d1fb6c9e49916a916ab51
    resource: repo://Cargo.toml
  - id: openwiki-source-f8d10828394c4129061d5b0e
    resource: repo://index.html
  - id: openwiki-source-ca67060e890937010b96de80
    resource: repo://src-tauri/Cargo.toml
  - id: openwiki-source-8fb4609cef6e3bffc73c48ee
    resource: repo://src-tauri/src/lib.rs
  - id: openwiki-source-99b0214e9f2113a0f6a2cf92
    resource: repo://src-tauri/src/main.rs
  - id: openwiki-source-4516375a404f2ecfea7b1416
    resource: repo://src/appStartup.ts
  - id: openwiki-source-79413a5dfd4675f6fb9be90c
    resource: repo://src/bootstrap.ts
  - id: openwiki-source-9f734184740062ede6ad22bb
    resource: repo://src/shell/AppShell.tsx
  - id: openwiki-source-aaa4ce0c7cdcf6d23989dc8e
    resource: repo://src/shell/features.ts
  - id: openwiki-source-95bcf408a2a50391138d158e
    resource: repo://src/state/model.ts
  - id: openwiki-source-ae0feccd1e1f9e6195ab8ec0
    resource: repo://tests/unit/chatShell.test.cjs
generated: { by: "codex", at: "2026-12-03T09:53:01.100Z" }
---

# 从启动页到桌面命令

桌面启动涉及两个入口。Rust 创建窗口所需的原生服务，WebView 加载随应用交付的前端。调试时可按屏幕上最后出现的内容定位代码。

## 窗口停在「正在打开 Loom」

[HTML 入口](../../index.html) 自带启动提示和重试按钮，加载的是 [bootstrap.ts](../../src/bootstrap.ts)。桌面环境先通过 IPC 取得当前文档的启动代次，再动态加载 [main.tsx](../../src/main.tsx) 渲染 React。外壳提交后才用同一个代次报告就绪，避免上一次加载迟到的确认被算到本次。启动链抛错时显示双语错误提示，点击重试重新加载文档。[启动握手](../../src/appStartup.ts) · [握手测试](../../tests/unit/appStartup.test.cjs)

## 已进入界面，切换功能时发生问题

[App](../../src/App.tsx) 提供主题和应用状态，[AppShell](../../src/shell/AppShell.tsx) 根据当前视图显示面板。初始视图是 Chat。左栏依次为 Chat、Learn、Research、Discuss，macOS 使用 ⌘1 至 ⌘4 切换，其他平台使用 Ctrl。Chat 从启动时保留挂载；另外三个功能在首次访问时加载，切走后仍保留状态。设置页只在打开时挂载，因此进入设置查看 Skills 时，正在运行的 Chat 仍能接收事件。[初始状态](../../src/state/model.ts) · [功能注册表](../../src/shell/features.ts) · [外壳交互测试](../../tests/unit/chatShell.test.cjs)

## 界面正常，桌面操作失败

默认桌面二进制由 [src-tauri/Cargo.toml](../../src-tauri/Cargo.toml) 指定。[main.rs](../../src-tauri/src/main.rs) 调用 `loom_lib::run()`；[lib.rs](../../src-tauri/src/lib.rs) 安装插件，并在 `generate_handler!` 中注册前端可调用的命令。追踪一次发送可从 `chat_send` 进入 Chat 模块；查找项目列表、模型来源或研究报告，则从相应的 `projects`、`agent::providers`、`research` 命令进入。仓库根的 [Cargo 工作区](../../Cargo.toml) 单独保存冻结的实验内核，桌面编译和测试使用 `src-tauri/Cargo.toml`。

继续阅读[一次 Chat 回合](chat.md)或[本机启动步骤](../operations/local.md)。
