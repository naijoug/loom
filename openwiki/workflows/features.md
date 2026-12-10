---
type: guide
title: 学习源码、研究问题与组织讨论
description: 根据想保留的产物选择 Learn、Research 或 Discuss，了解共享 Agent 层、各功能的存储边界和 Skills 所在位置。
tags: [learn, research, discuss, skills, agent]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-03T09:53:01.100Z
sources:
  - id: openwiki-source-f596ceb001263ae0fedf7e61
    resource: repo://src-tauri/src/discuss/commands.rs
  - id: openwiki-source-7dd08e864bb0aedeccddb9fa
    resource: repo://src-tauri/src/discuss/jobs.rs
  - id: openwiki-source-72645009a5b82f88159ed1fa
    resource: repo://src-tauri/src/discuss/store.rs
  - id: openwiki-source-97a039085f73f24c217465a2
    resource: repo://src-tauri/src/learn/commands.rs
  - id: openwiki-source-40cd9cfc51c871369bf4a9c5
    resource: repo://src-tauri/src/learn/jobs.rs
  - id: openwiki-source-5aa487b9edc98db415d10485
    resource: repo://src-tauri/src/learn/store.rs
  - id: openwiki-source-8fb4609cef6e3bffc73c48ee
    resource: repo://src-tauri/src/lib.rs
  - id: openwiki-source-74293dbc54d43aa04bba2c84
    resource: repo://src-tauri/src/research/commands.rs
  - id: openwiki-source-d764b12e0730c0508978d82f
    resource: repo://src-tauri/src/research/jobs.rs
  - id: openwiki-source-a434ef3d01151f2560ed8b62
    resource: repo://src-tauri/src/research/target_commands.rs
  - id: openwiki-source-a31f223e3eabc07274a9e968
    resource: repo://src/features/settings/SettingsPage.tsx
  - id: openwiki-source-1a5f32ce956445218ca561a9
    resource: repo://tests/unit/discuss.test.cjs
  - id: openwiki-source-ee095cb076351b1fc3af65d5
    resource: repo://tests/unit/learn.test.cjs
  - id: openwiki-source-be88c8bfca304cd87026df25
    resource: repo://tests/unit/research.test.cjs
generated: { by: "codex", at: "2026-12-03T09:53:01.100Z" }
---

# 学习源码、研究问题与组织讨论

## Learn：从一份材料开始

输入公开 GitHub 仓库或 HTTPS 网页，选择学习语言、深度和 Agent。仓库可以指定 Git 引用，网页学习使用网页快照。源码学习要求支持工具的内建 CLI。阅读学习页时可以从引用跳到对应文件和行段，也可以选定源码提问。查找生成的内容时，从学习记录进入页面、源码树或作业日志。实现将学习页、检出的源码和日志归到同一份学习记录下。[创建与读取命令](../../src-tauri/src/learn/commands.rs) · [学习存储](../../src-tauri/src/learn/store.rs) · [引用跳转测试](../../tests/unit/learn.test.cjs)

## Research：围绕一个问题保留报告

普通研究从问题开始，可附带一个已在 Loom 打开的项目。每一轮问题对应一份报告；在界面选择某轮，可以查看引用，也能针对那份报告追问。最后一个问题失败时，可以查看错误摘要并重试。[命令实现](../../src-tauri/src/research/commands.rs) · [报告、追问与重试测试](../../tests/unit/research.test.cjs)

源码中还存在独立的多目标研究命令。定位普通问答先看 `research_create` 和 `research_ask`；定位目标预检则看 `research_preflight`，其生产路径要求 macOS 并显式开启 `LOOM_RESEARCH_TARGETS=1`。[多目标预检](../../src-tauri/src/research/target_commands.rs)

## Discuss：比较多位参与者的判断

为同一议题选择 2 至 4 个互不重复的 Agent 与模型组合。开始前界面展示预计调用次数，后端也会核对确认值：两位参与者需要确认 5 次，三位需要 7 次，四位需要 9 次。部分任务失败后，已完成的报告仍可阅读；重试单个任务需另外确认 1 次调用。[后端校验](../../src-tauri/src/discuss/commands.rs) · [部分结果和重试测试](../../tests/unit/discuss.test.cjs)

## 共享执行与独立存储

三个功能的作业都使用 Rust 的 Agent 层准备调用并运行。要追踪 CLI 参数或执行结果，沿各自的 `jobs.rs` 找到 `agent::prepare_invocation` 和 `agent::run`。要追踪产物，则看各自的存储模块：学习记录、研究轮次和讨论报告各有自己的读写入口。[Learn 作业](../../src-tauri/src/learn/jobs.rs) · [Research 作业](../../src-tauri/src/research/jobs.rs) · [Discuss 作业](../../src-tauri/src/discuss/jobs.rs) · [研究存储](../../src-tauri/src/research/store.rs) · [讨论存储](../../src-tauri/src/discuss/store.rs)

技能管理位于 **Settings → Skills**。从这里查看技能库、管理来源、安装和翻译。处理安装问题可沿后端的计划、应用、恢复命令追踪；检查设置打开期间的 Chat 更新可读外壳测试。[设置入口](../../src/features/settings/SettingsPage.tsx) · [Skills 命令注册](../../src-tauri/src/lib.rs) · [Chat 与 Skills 切换测试](../../tests/unit/chatShell.test.cjs)
