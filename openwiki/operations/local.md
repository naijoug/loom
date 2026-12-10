---
type: guide
title: 在本机启动、预览与验证
description: 按仓库工具链安装依赖，在桌面运行真实 Chat 或在浏览器查看合成会话，并选择对应的检查命令。
tags: [development, preview, testing, tauri]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-03T09:53:01.100Z
sources:
  - id: openwiki-source-164e2da859b5277df81c7d94
    resource: repo://.github/workflows/ci.yml
  - id: openwiki-source-5b54a58d1b51cd490b0e7162
    resource: repo://package.json
  - id: openwiki-source-37383cb8868a217504ea74bc
    resource: repo://scripts/chat-smoke.sh
  - id: openwiki-source-f9fafda300b014057921ac73
    resource: repo://scripts/check.sh
  - id: openwiki-source-a970fde41c7ea252e457c321
    resource: repo://scripts/debug.sh
  - id: openwiki-source-dd103647b12a66e3882441e7
    resource: repo://scripts/preview.sh
  - id: openwiki-source-68dc71ea548e22246f0255c2
    resource: repo://scripts/run-tests.mjs
  - id: openwiki-source-fdb241eacece874d0409bc54
    resource: repo://scripts/simple-chat-smoke.sh
  - id: openwiki-source-ca67060e890937010b96de80
    resource: repo://src-tauri/Cargo.toml
  - id: openwiki-source-0abfee918aaf0d7e3ea712fc
    resource: repo://src-tauri/tauri.conf.json
  - id: openwiki-source-95bfccfd0c712f6e72040e0d
    resource: repo://src/main.tsx
generated: { by: "codex", at: "2026-12-03T09:53:01.100Z" }
---

# 在本机启动、预览与验证

## 准备环境

从仓库根目录运行命令。可沿用 CI 的 Node.js 22 和 pnpm 11。桌面端还需要 Rust 工具链和平台的 Tauri 系统依赖，桌面包声明的最低 Rust 版本为 1.90。Linux 开发者可参考 CI 的 WebKitGTK 等依赖清单；运行完整检查还要安装 rustfmt 和 Clippy。[CI 配置](../../.github/workflows/ci.yml) · [桌面包清单](../../src-tauri/Cargo.toml)

```sh
pnpm install --frozen-lockfile
```

## 运行桌面应用

```sh
scripts/debug.sh stop
scripts/debug.sh desktop
```

默认配置下，脚本在前台执行 `pnpm tauri dev`，由 Tauri 启动监听 `127.0.0.1:1420` 的 Vite 服务。窗口打开后进入 Chat。要验证一次真实 CLI 调用，请先准备好可用的本机 Agent 和相应登录或模型配置，在桌面端选项目、新建会话并发送消息。使用结束后在另一个终端执行 `scripts/debug.sh stop`。[启动脚本](../../scripts/debug.sh) · [Tauri 开发配置](../../src-tauri/tauri.conf.json) · [Chat 执行过程](../architecture/chat.md)

## 只查看网页界面

```sh
scripts/debug.sh stop
scripts/debug.sh web
scripts/debug.sh status
```

在浏览器打开 `http://127.0.0.1:1420/?fixture=simple-chat`。开发模式下这个参数注入合成项目与会话，适合检查布局、切页和输入交互。网页脚本在后台启动 Vite，确认端口监听后输出 URL、PID 与日志路径。启动失败时先查 `/tmp/loom-preview-vite.log`，确认 1420 端口可用；验证结束执行 `scripts/debug.sh stop`。[网页脚本](../../scripts/preview.sh) · [开发样例入口](../../src/main.tsx)

## 选择验证命令

| 想验证什么 | 在仓库根目录执行 | 覆盖范围 |
| --- | --- | --- |
| 启动握手 | `pnpm test tests/unit/appStartup.test.cjs` | 编译测试用 TypeScript，验证就绪回执和失败提示 |
| 全部前端单元测试 | `pnpm test` | 执行 `tests/unit` 下的测试 |
| 本机进程能否驱动 Chat | `pnpm smoke:chat` | 运行 Rust Chat 测试，包含真实本地样例子进程，无需请求模型 |
| 合成网页交互 | `pnpm smoke:visual` | 启动网页样例并运行交互检查，退出时清理预览 |
| 完整工程检查 | `pnpm check` | 分层与格式、发布文档、提示词、前端测试和构建、桌面 Rust 格式、Clippy 与测试 |

测试入口见[前端测试运行器](../../scripts/run-tests.mjs)、[Chat 进程测试脚本](../../scripts/chat-smoke.sh)、[网页交互脚本](../../scripts/simple-chat-smoke.sh)和[工程检查脚本](../../scripts/check.sh)。
