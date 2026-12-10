---
type: architecture
title: 一次 Chat 回合如何执行与恢复
description: 从输入框追踪到 Rust 的回合受理、Agent 执行与事件落盘，并定位重复发送和流式消息缺失。
tags: [chat, agent, persistence, replay]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-03T09:53:01.100Z
sources:
  - id: openwiki-source-448da152680d29822703a630
    resource: repo://src-tauri/src/chat/mod.rs
  - id: openwiki-source-aba1f2b84e9c8dc82ed1387f
    resource: repo://src-tauri/src/chat/repository.rs
  - id: openwiki-source-ae35c157d65ea6bc3fa9425f
    resource: repo://src-tauri/src/chat/service.rs
  - id: openwiki-source-aa65b45b5188c887a2e38f00
    resource: repo://src/features/chat/ChatComposer.tsx
  - id: openwiki-source-213be8a0d5a42f727b8136cd
    resource: repo://src/features/chat/useChatBridge.ts
  - id: openwiki-source-e7bce76f9635c2e4eb2f06b4
    resource: repo://tests/unit/chatBridge.test.cjs
  - id: openwiki-source-55031ec2cf35d8ac8e2b0d6a
    resource: repo://tests/unit/chatSendController.test.cjs
generated: { by: "codex", at: "2026-12-03T09:53:01.100Z" }
---

# 一次 Chat 回合如何执行与恢复

Loom 按项目保存会话。一次发送有两个可观察的时刻：Rust 受理回合时返回回合编号，Agent 结束后再把结果写入会话。因此看到用户消息和正在生成的回复，表示请求已受理。

## 从输入框到 Agent

1. 在 Chat 选择项目、会话、Agent 与权限。Ask 模式由输入框在发送前要求确认本回合。Rust 将权限映射到执行阶段，再按 Agent 适配器准备调用。[输入框](../../src/features/chat/ChatComposer.tsx) · [权限映射与命令](../../src-tauri/src/chat/mod.rs)
2. 如果 IPC 返回前连接中断，前端重试会沿用原请求编号。后端按会话核对受理记录，相同请求可以取回原结果；只有首次受理才启动执行。后端还会核对会话所属项目，以及调用的工作目录是否位于项目内。[发送控制器测试](../../tests/unit/chatSendController.test.cjs) · [会话仓储](../../src-tauri/src/chat/repository.rs)
3. 受理后，后台任务执行准备好的调用。运行服务把流式事件追加到仓储，再通知前端；回合结束时记录完成、取消、超时或失败。保存终态失败时，前端收到单独的错误通知。[命令实现](../../src-tauri/src/chat/mod.rs) · [运行与收尾](../../src-tauri/src/chat/service.rs)

## 重开会话或排查中断

项目下的 `.loom/chat/v2/sessions/<session-id>/` 包含会话事件日志 `events.jsonl` 和按回合分开的 `runs/<turn-id>/`。排查 CLI 失败时可用回合编号对应脱敏的标准输出、标准错误以及退出信息。[日志与恢复测试](../../src-tauri/src/chat/service.rs)

桌面界面先订阅事件，再读取所选会话的快照。发现序号缺口或窗口重新获得焦点时，前端用最后收到的序号分页补读事件；需要重建显示状态时重新取快照。切换会话后，前一个会话的迟到响应会被忽略。[事件桥](../../src/features/chat/useChatBridge.ts) · [遗漏终态、分页与切换会话测试](../../tests/unit/chatBridge.test.cjs)

运行本地进程测试见[本机验证](../operations/local.md)。
