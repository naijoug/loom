---
type: quickstart
title: 从哪里开始读 Loom
description: 从默认 Chat 首页认识 Loom，按本地启动、界面入口、一次 Agent 调用和学习研究工作流找到对应源码与测试。
tags: [quickstart, desktop, chat, navigation]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-03T09:53:01.100Z
sources:
  - id: openwiki-source-a970fde41c7ea252e457c321
    resource: repo://scripts/debug.sh
  - id: openwiki-source-dd103647b12a66e3882441e7
    resource: repo://scripts/preview.sh
  - id: openwiki-source-448da152680d29822703a630
    resource: repo://src-tauri/src/chat/mod.rs
  - id: openwiki-source-8fb4609cef6e3bffc73c48ee
    resource: repo://src-tauri/src/lib.rs
  - id: openwiki-source-aaa4ce0c7cdcf6d23989dc8e
    resource: repo://src/shell/features.ts
  - id: openwiki-source-95bcf408a2a50391138d158e
    resource: repo://src/state/model.ts
  - id: openwiki-source-ae0feccd1e1f9e6195ab8ec0
    resource: repo://tests/unit/chatShell.test.cjs
generated: { by: "codex", at: "2026-12-03T09:53:01.100Z" }
---

# 从哪里开始读 Loom

Loom 是本机 Agent 工作台。打开桌面应用先进入 **Chat**，选择项目后即可在该项目中建立会话。阅读源码时可沿同一条路径：React 负责窗口里的选择、输入和展示，Tauri 把操作交给 Rust，Rust 准备 Agent 调用并保存会话结果。[初始状态](../src/state/model.ts) · [桌面命令入口](../src-tauri/src/lib.rs) · [Chat 命令](../src-tauri/src/chat/mod.rs)

| 你想做什么 | 从这里开始 |
| --- | --- |
| 第一次在本机打开 Loom，或只想看看界面 | [在本机启动、预览与验证](operations/local.md)列出工具版本、桌面和网页命令、日志与测试。 |
| 找到第一个加载的文件，弄清窗口如何进入 Chat | [从启动页到桌面命令](architecture/startup.md)串起 HTML、React 外壳、视图切换与 Rust 入口。 |
| 跟踪一条消息为何重复、丢失或停在生成中 | [一次 Chat 回合如何执行与恢复](architecture/chat.md)说明请求编号、进程启动、项目日志和事件补读。 |
| 阅读仓库、就一个问题留存报告，或比较多位 Agent 的意见 | [学习源码、研究问题与组织讨论](workflows/features.md)按输入和产物说明 Learn、Research、Discuss，也标出 Skills 的管理入口。 |

## 先跑起来

准备好依赖后，在仓库根目录运行：

```sh
pnpm install --frozen-lockfile
scripts/debug.sh stop
scripts/debug.sh desktop
```

窗口关闭后执行 `scripts/debug.sh stop` 清理开发进程。仅体验样例会话可改用 `scripts/debug.sh web`，然后打开终端打印的样例地址。[调试脚本](../scripts/debug.sh) · [网页预览脚本](../scripts/preview.sh)

## 阅读当前产品范围

左栏提供 Chat、Learn、Research、Discuss，技能管理位于 Settings → Skills。默认 Chat 和设置页不读取旧 Task 数据，也不订阅 Planning 事件。排查当前桌面行为可从外壳测试开始，它实际切换页面并检查发出的 IPC 调用。[功能注册表](../src/shell/features.ts) · [外壳测试](../tests/unit/chatShell.test.cjs)
