# 计划文档索引

## 2026-12-01

- 09:27-reading-workspaces.md
  > （实施并验证）学习导读和步骤导航、研究单报告与引用、讨论结论与参与者对照；完整检查、桌面构建和浏览器视觉矩阵通过。

- 08:22-learn-guided-study.md
  > （实施并验证）Learn 源码选区追问、功能走读、早期材料和公开网站快照；完整门禁、视觉回归、桌面构建、真实 Codex 仓库与网页样本通过。

## 2026-11-03

- 18:12-learn-discover.md
  > （D1–D2 完成；真实 GitHub 与 Codex 回合已验证，桌面窗口点击未验证；11-05 同步实际 < 1180px 面板断点）Learn 新建页改为两栏：表单 + GitHub 热门（搜索 API 按时间窗内新建仓库 star 排序近似 trending，可选语言，缓存 10 分钟）与右侧“发现”对话（Agent 回复 + JSON 搜索词/仓库名，Rust 校验后调 GitHub 搜索，只展示真实存在的仓库卡片，可一键填入学习表单）；不新增依赖、不抓取 HTML、对话不持久化但保留脱敏执行记录。

## 2026-11-02

- 21:54-loom-agent-cli.md
  > （A0 已完成（11-03 02:04，已提交）：无窗口配置目录与只读 Agent 加载；A1 已完成（11-03 06:34，已提交）：私有 `providers.json`、key 来源与 revision/锁、Base URL 规则、`provider_*` 四个命令与契约；A2 已完成（11-03 07:21，已提交）：Claude/Codex/OpenCode 按单次调用注入 provider（实测 Codex 只支持 Responses、Claude 需置空 settings 里的 token、OpenCode 需 `--standalone`），`providerId`、续聊指纹、删除保护；随后修复 OpenCode 2.x adapter（`--dir` 已移除、权限改走内联配置、设置 `PWD`）；A3 已完成（11-03 08:28，已提交）：`api` 执行器直连 Anthropic / OpenAI Responses / OpenAI Chat 流式接口，复用停止、超时、关停与输出预算，错误按状态分类且不回显上游正文，功能用 `needs_tools` 声明，Discuss 无项目讨论可用；A4 已完成（11-03 08:47，已提交）：无窗口 `loom-agent`（list/doctor/provider/run，NDJSON，退出码 0/1/2/124/130，Ctrl-C 两段停止），请求与 Chat 一回合一致，key 只从非终端 stdin 读，每次运行写 0600 脱敏执行记录；A5 已完成（11-03 15:15，已提交）：设计稿经确认后实现 Settings“模型来源”页签（预设、key 只显示来源、就地测试、引用保护、revision 冲突横幅）、Agents 页模型来源列与下拉、“+ 直连 API”，共享 AgentPicker 显示“执行器 · 来源”并在需要工具的功能里置灰直连 API，Discuss 无项目时可选直连 API；A6 已完成（11-03 18:20，已提交 `7597540`）：层检查加 `agent_cli` 依赖范围、`loom-agent` 二进制与“功能不直接用 reqwest”（具名白名单），新增 `docs/agent-cli.md` 并更新 agent 层、适配器、安全、架构、测试文档，`requirements.md` 待确认；A7 真实验收（11-03 18:59，已提交 `7dfafef`）：三种模式与 magpie 网关、Discuss 无项目模式 C 均有真实通过，Z.ai 429 记 blocked，ps/记录/日志无 key，Ctrl-C 退出 130，见 `docs/dogfood/2026-11-03-agent-modes.md`；用户已接受第 6 节推荐答案。22:28 参考 magpie 修订；11-03 按 `93c36f9` 复核：私有文件写入先移到 `storage`、API 运行沿用取消闭包与操作守卫、用 `chunk()` 读流不改依赖、补 `api` 执行器校验与启动检查）`crate::agent` 拆成“执行器 × 模型来源”两维，支持三种模式：本地 CLI 自带登录（现状）、本地 CLI + API Key（按单次调用注入 Base URL/Key/模型，不改 CLI 全局配置、清理继承的同族环境变量）、直连 API（Anthropic / OpenAI Responses / OpenAI 兼容，首版无工具，先开放给 CLI 与 Discuss 纯文本轮次）。新增私有 `providers.json`（沿用 Skills 翻译的密钥约定，允许本机/内网 http 以接 magpie 网关）和无窗口 `loom-agent`（list/doctor/provider/run，NDJSON）；桌面继续走 Tauri IPC。A0 只读配置 → A1 provider/密钥 → A2∥A3 两种新模式 → A4 CLI → A5 Settings 设计与实现 → A6 门禁文档 → A7 真实验收。不做网关/failover，不读 CLI 订阅凭据。

- 21:36-learn-ui-redesign.md
  > （U1 两栏布局 / 切换器 / 进度弹层 / 更多菜单 / 窄窗口抽屉、U2 学习入口 / 已读状态 / 翻页 / 按页生成、U3 架构图层名上置 / 全名 / 悬停聚焦显示依赖 / 正文去重、U4 键盘 / 视觉矩阵 / 完整检查 / 真实学习资料只读渲染已完成；桌面端目视查看待用户确认）按用户桌面实测要求重设计 Learn：两栏布局（学习切换器 + 页面目录）、精简头部与进度弹层、Overview 学习入口与上一页/下一页、按页生成、架构图全名显示与悬停高亮依赖；只改前端与设计稿，不改 Rust、IPC 与已有学习资料，不新增依赖。U0 设计稿确认后再实施 U1–U4。

## 2026-10-28

- 04:41-research-targets-and-experiments.md
  > （实施中：R0–R2 后端阶段通过；下一步 R3，本方向后续入口）v2/租约/幂等、不可变材料、磁盘与恢复、直接 Tauri invoke/退出、目录/独立 JS/ASAR 静态采集与真实 CLI 验证完成；完整检查及桌面构建通过。目标 UI 未开放，R3–R7、E0–E2 继续实施，尚未整体验收，不恢复冻结 Workbench。

- 02:48-native-webview-restart.md
  > （应用层恢复修复与验证完成）承接 P8 重启空白：新增就绪握手、启动阶段最多一次自动重载、原生提示/手动恢复与有界诊断；两类故障注入、5 次正常原生启动、桌面 smoke 正反例、合成矩阵与完整门禁 148/328 通过。原始单次 OS/绘制触发未独立复现，保留限制，不清用户数据。

## 2026-10-26

- 22:42-agent-layer-and-activity-rail.md
  > （P0–P8 工程与本轮验收收尾，2026-10-28：Learn 提交 `849d223`，特征测试 `7049270`，Agent 配置/能力/参数/诊断迁入 `src-tauri/src/agent/`；通用 runner `agent::run` 与 `AgentEvent`/`AgentOutcome` 落地，Learn 不再引用 Chat，`check-layers.mjs` 接入 `pnpm check`，真实 Codex Chat 复跑通过；P4 统一错误格式“摘要 + 空行 + 详情”、带缓存的启动前检查（Chat 发送前也检查）、`broken` 诊断状态与共享 `ErrorText`；P5 左侧功能栏与功能注册表、共享 `Markdown` / `AgentPicker`、前端分层规则、功能栏视觉矩阵；P6 Research MVP（`research/` 存储、作业、追问续接 / 回放、引用校验，功能栏第 3 项，共享 `SourceViewer` / `source_files`，真实 Codex 验收）；P7 Discuss 已实现：2–4 人两轮+汇总、逐项失败/重试及过时传播、调用确认与持久化；check 143/322、合成矩阵与 Codex+Claude 真实 5/5 通过；P8 已收尾：公共生命周期接口与分层漏检修复、Agent 架构文档；check 145/322、app/no-bundle、合成矩阵及原生关键链路通过；一次重启空白后续已补应用层恢复并验证（见 10-28 计划），原始底层触发仍未完全确认，不等于发布通过；P1/P4 记录的僵尸进程组偶发 EPERM 及两个 HTTP 取消测试的时序偶发已修复）按用户要求参考 Codex 布局：新增独立 Rust `agent/` 调用层（配置、能力、参数、启动前检查、runner、流解析、错误约定），Chat 与 Learn 只经它调用 Agent、功能模块互不引用（`check-layers.mjs` 守护）；前端左侧功能栏以 Chat 为默认主页，Learn / Research / Discuss 并列，Settings 置底；Research（单 Agent 带引用报告 + 追问）与 Discuss（2–4 Agent 两轮 + 汇总）作为 MVP。P0 先提交 Learn，P1 特征测试保护 P2–P4 纯重构，P5 导航，P6/P7 新功能，P8 文档验收。

- 19:26-learn-repo-study-module.md
  > （L0–L5、L7 已实施，待用户验收；L6 未做）顶层 Learn：输入公开 GitHub 地址并选择 Agent 与模型，加固浅克隆固定 commit，Rust 静态清单 + 只读 CLI 生成经校验的架构、L1–L3 模块 Wiki 与术语表，`loom-src:` 引用在应用内查看器定位；适配器新增模型选择。check、Learn 视觉矩阵通过；真实研究 Codex 完成、Claude 本机代理认证失败（blocked），见验收记录；计划第 0 节列出实现偏差。

## 2026-10-25

- 23:41-skills-function-migration-retirement.md
  > （源码清理完成；用户更新范围）源 skills `9167bb6` 删除 Manager 的 136 个受管文件与入口，生成产物移出；内容独立检查 32/326 通过，归档保全。Loom 撤下旧数据预览/解析代码，管理功能和 v2 恢复保留；完整工作区 check 125/265、bundle/视觉通过。旧数据迁移取消，真实账号与历史桌面隔离仍 blocked。

- 22:59-skills-migration-preview.md
  > （历史切片；用户已取消）M4-01 曾以 `b5eca66` 完成只读预览；最新要求不处理旧数据，入口撤下，备份/暂存/接管/回滚不再推进，历史证据保留。


## 2026-10-21

- 06:12-skills-module-migration.md
  > （管理功能已分项迁入；范围已更新）来源、安装/更新/卸载、共享指令/恢复、CLI/TUI/ng、翻译/交互保留；2026-10-25 用户取消旧数据迁移并授权源 Manager 代码退役，执行转当日功能退役计划。M3-04 账号实测与 G1 桌面源码隔离仍 blocked，不宣称原 G2 全部通过。


- 00:53-chat-gfm-markdown.md
  > （完成并提交；`pnpm check` 与 `smoke:visual` 通过，Markdown 依赖约 +54 kB gzip；2026-10-26 用户验收桌面外链由系统浏览器打开）Chat 改用完整 GFM Markdown 渲染：`react-markdown` + `remark-gfm` + `remark-cjk-friendly`，原始 HTML 按字面显示，`http(s)`/`mailto` 链接经 opener 在系统浏览器打开，WebView 不导航；修复 Codex 多条 `agent_message`、Claude 新文本块与 OpenCode 多个 text part 拼接时缺少段落分隔；OpenUI 卡片继续可用，不改存储与 IPC。

## 2026-10-20

- 18:25-openui-inline-cards-experiment.md
  > （O0 可行性探针 passed，见 dogfood/2026-10-20-openui-probe.md：Claude Code 2.1.304（本机后端 GLM-5.3）的 `--append-system-prompt` 每轮须重传，3/3 有效回合产出可解析卡片，每次调用 +1048 token，卡片 chunk gzip 约 60 KB；回退改为依据解析错误；O1 已完成 `b6c4d47`：依赖、devtools 别名、组件库、提示词生成与 `--check`、单测 5/5，不设模型可触发的动作；O2 已完成：设置 `experimentalInlineCards`、能力 `inlineCards`（仅 Claude）、每轮 `--append-system-prompt` 注入、执行记录脱敏、仅生效时计入续聊指纹，`e391d51`；O3 已完成 `0dff105`：懒加载卡片 chunk（gzip 63 KB，主包 +0.55 KB gzip）、依据解析结果回退源码、Loom 自有查看源码/复制/插入按钮、设置“实验”分区，`pnpm check` 与 `smoke:visual` 通过；O4 已完成 `98fbd2f`：`smoke:visual` 覆盖卡片渲染/回退/插入不发送/深色中文/窄窗口，外部请求 0；O5 已完成，见 dogfood/2026-10-20-openui-acceptance.md：真实链路 20 回合，代码块 7/7 可解析、无误出卡片、项目写入 0、提示词脱敏，但出卡率 Research 5/7、Code 2/7 未达 S6（GLM-5.3 工具误判与偏好 Markdown 表格），每次调用 +1.05k token；结论继续实验、不转正，桌面端交互待人工验收）以默认关闭的实验开关试点 OpenUI 内联卡片：只引入 `@openuidev/react-lang` 和 `zod`，Loom 自有 4 个组件（文件清单、变更摘要、表格、检查清单）；Claude Code 通过 `--append-system-prompt` 注入编译期生成的内联模式提示词，并把开关状态计入续聊指纹；前端按 ` ```openui-lang ` 代码块懒加载渲染，不传 `toolProvider`，解析失败回退为源码；屏蔽 devtools CDN 与安装遥测；不改 v2 存储和 IPC。

- 05:55-chat-ui-polish.md
  > （代码完成，合成网页与 smoke:visual 已验证；桌面已由用户确认 Auto-run 与切换 Agent 提示条；已提交）按 Claude Design 画布打磨简化 Chat 的界面：lucide 图标替换文本字符，Research/Code 模式着色，Composer、斜杠菜单与 Agent 菜单补全信息，用应用内提示条替换 Auto-run 与切换 Agent 的 `window.confirm`，新会话页与设置页改为分区卡片；只改前端，不改存储与适配器。

- 01:01-simple-chat-implementation.md
  > （工程与资料收尾完成，2026-10-26 当前 main 复核通过，待用户桌面验收；代码 `7e1dfcb`/`3dd9a9f`，首版资料 `0acbb10`；check 与 tauri no-bundle 通过；原生验收由用户接手；已核实本地 main 包含实现，补齐项目折叠刷新恢复的合成回归）00:44 重构计划的执行拆解：10 个可独立 Review 的 PR（CLI 实测、入口收敛与 ErrorBoundary、Agent 探测与按项目聚合会话、OpenCode 适配与工具事件配对、会话界面（新会话只选模式）、Composer 斜杠命令与输入框内 Agent 选择、英文优先 i18n（可切简体中文）、设置精简、删除旧工作流、文档与真实验收），对应 Claude Design 初版 UI 画布与设计令牌。

- 00:44-simple-cli-chat-refactor.md
  > （工程交付完成，2026-10-26 已核实实现进入本地 main；R0–R4 代码与 R5 资料已提交，产品验收待用户执行；成功标准 1/7/8 passed，2–5/9/10 partial，Grok blocked）把 Loom 收敛为 Claude Code 式本机 CLI Chat：会话按项目分组，会话级「Research / Code」模式（复用 explore/ask/auto，不改 schema）；界面英文优先、可切简体中文，Agent 在输入框中选择；基于现有 Chat 运行链，调用已安装的 Claude Code / Codex / OpenCode / Grok；新增 OpenCode 适配与通用探测，重做单列转录、工具卡片和斜杠命令 Composer，移除旧 Task 工作流，冻结新内核。

## 2026-10-15

- 22:06-auto-optimization-experiments.md
  > （历史设计，未实施；新实施入口为 2026-10-28 04:41 计划 B 线）借鉴 autoresearch 的基线—候选—固定评测—保留/丢弃循环，设计新内核自动优化实验；首版为 macOS 可信本地项目、单 Agent/单指标/串行 Node CPU 模板，覆盖受管快照、宿主评分、预算、暂停/停止/恢复、最佳补丁与报告。E0–E5 均未执行，新内核已冻结。

- 10:51-rea-research-module.md
  > （冻结历史实现：R0–R1 曾通过，R2 部分实施；新实施入口为 2026-10-28 04:41 计划 A 线）研究 REA 6.5.0 CLI/MCP/Evidence 契约，保存 207 工具 fixture。包路径验证、MCP supervisor、Source 权限策略及 Claude/Pi worker 工具桥位于已冻结内核，不进入当前桌面 Research；历史通过不等于当前接入可用。进度事件与 Evidence UI 未完成，新版本及当前 CLI 架构需重新验证。

- 01:16-macos-app-update.md
  > （代码实施完成，分发待验收）已完成更新按钮、Rust 全局安装准入、草稿恢复与双架构 GitHub Releases 草稿流水线；完整检查和无 bundle 构建通过，签名/公证凭据已于 10-16 复用配置，真实 CI 构建与两版升级仍待验收。

## 2026-09-30

- 13:17-craft-parity-rebuild.md
  > （已暂停，由 2026-10-20 简化 Chat 取代；以下为冻结时历史状态。2026-10-10 正式 Claude/Pi worker 本机 HTTP 10/10、原生连接与 Claude SDK 拒绝/停止/再发/允许/重启已补验，环境阻塞解除；bundled SDK Bun 初始化与 inventory 解析已修复，定向回归 6/6。F04 已补列 M1 标记/归档与重启恢复证据；Pi 原生拒绝已测、停止/再发/允许因锁屏 blocked，机器摘要已同步。M0/M1 未收口、M2 未到出口、F01–F23 无 passed，真实账户/生命周期能力等继续）保留 Tauri/React/Rust，以 Craft v0.14.0 固定 SHA 完整复刻，按 M0–M8 验收。

## 2026-09-22

- 14:29-chat-progress-review-fixes.md
  > （本地修复完成，真实 CLI 验收待授权）已分离 Chat/Task 路由及 Planning 订阅，活动补流按字节索引读取，修正文档与调试进程误识别；前端 172/Rust 289/集成 2、默认 app 构建与原生切换/空会话导出/正常重启通过，代码清单与证据已保存。

## 2026-09-20

- 10:12-agent-guidance-optimization.md
  > （已完成，M1–M3）统一 Chat 范围、权限现状与验证矩阵，修复续聊历史重复与配置切换句柄，精简规划提示词并支持有证据的发布状态推进；前端/Rust/桌面构建通过，真实模型行为比较未运行。

## 2026-09-17

- 10:55-craft-chat-phase2.md
  > （历史切片，P2-M0–M1/M3 已合入 main；P2-M2 defer）Ask 确认门 + 超时指示；继续工作转 10:15 重构计划。

- 10:15-local-agent-chat-rebuild.md
  > （整体仍实施中；当前切片转 09-22 Review 修复）仓储/补流/幂等、回合日志、导出与正常退出接线已落地，Chat Shell 已分离。真实文件/停止验收因私人 skill 外发待授权；运行中/异常退出、剩余交互与发布候选门禁未完成。

- 09:03-craft-inspired-local-agent-chat.md
  > （已完成合入 main，M0–M5；后续入口转 10:15）Craft Phase 1 历史；见 `docs/dogfood/craft-chat-phase1-checklist.md`。

## 2026-09-14

- 20:06-chat-first-refactor.md
  > 规划把 Loom 重构为可调用本地 Codex / Claude Code / Grok CLI 的 Grok-Bot 式 chat-first UX：新增 ChatSession 与 Chat UI，复用 agent_adapter / command_runner / stream；Board/Planning 降为 advanced；不重写任务状态机，Cloud Agents 不可用故走本机实现。

## 2026-08-20

- 01:45-testing-pane-state-coverage.md
  > 规划把 validation evidence 的 intent / task scope 边界提升到 Testing Pane 组件级覆盖，补验证运行中、失败、通过待人工接收和 preview / unrelated task 不应解锁的 UI 断言，并以 `pnpm test` / `pnpm check` 收口。

## 2026-08-07

- 10:00-beta-release-readiness.md
  > 规划 Loom 从个人 dogfood 稳定版走向邀请制公开 Beta 的发布准备边界：先补 Beta scope、安全说明、反馈模板，再处理 macOS 可复现产物、安装/卸载、隐私披露、诊断包复核和小范围试用回收机制。

## 2026-08-05

- 11:14-project-optimization.md
  > （已完成，M0–M5）稳定化分支已固化版本/契约/进程仓储底座、前端流程拆分、分层测试、中文默认工作流、结构化 blocker、脱敏诊断包与性能预算；100 项前端、189 项 Rust 单元、2 项 Rust 集成、30 屏视觉差异、release/DMG 和两轮桌面重启均通过。

## 2026-07-24

- 08:55-complete-version.md
  > （已完成，M0–M6）完整闭环已覆盖权威状态机、安全执行/恢复、统一 Agent adapter、独立实施 Review、结构化反馈附件、日志洞察、Git baseline 归因及可导出 JSON/Markdown 总结；85 项前端测试、166 项 Rust 测试、完整 smoke、严格 dogfood、Tauri release/DMG 和真实桌面验收均通过。

## 2026-06-26

- 17:38-ui-2026-06-impl.md
  > （已完成，M0–M6）把 `.designs/loom-ui-2026-06/` 深色技术工作台设计（5 个核心流程页面 + 共享 Shell + 设计令牌）落地到现有 Tauri + React 代码：先行落地 `--loom-*` 别名层与重构 AppLayout/Sidebar/Header miniStepper 外壳（M0），再逐页对齐规划讨论室/任务看板/执行中/调试验收/交付总结（M1–M5），仅覆盖视觉与交互层，后端能力与状态机保持现状。验证：`pnpm test` 81/81、`pnpm build`、`cargo test` 123/123、`pnpm smoke:visual` 26 屏全过。（2026-06-26 plan-review 修订：明确令牌为命名空间对齐而非值迁移，定方案 A 别名层、不强制改名存量约 1144 处旧引用；删除冗余 CDN 字体任务、确认 Geist Mono 已 `@fontsource` 自托管；miniStepper 已是 4 段，改为只调状态色 + 标签中文化并列入待确认。）

## 2026-06-25

- 19:35-settings-refactor.md
  > 规划 Settings 页面真实化重构：盘点当前假功能，删除无实现的通知/外观/更新等控件，保留并实现主题、Agent 管理、项目命令、安全护栏和真实 About 信息。（2026-06-26 plan-review 修订：补开工前置条件——须先落地在途 loop-engine 重构；改正 main.tsx 主题误读，主题改走 settings-backed 而非改 main.tsx；明确保留 `safety` tab 不新建 commands tab；SessionPane 纳入 slot 共享一致性；校准代码行锚。）

- 14:54-loop-engine-consolidation-fix.md
  > （已完成，方案 B）承接 10:21 的 code review：用 `loopPolicy` 作为 implement/testing 自动修复循环的单一策略源，已补 `SessionPane.startedAtMs`、TestingPane 有界自动修复、wall-clock timeout ticker、`terminationReason=timeout` 持久化通道，并删除测过但不跑的 `loop_engine.rs`/`validation.rs`。

- 10:21-loop-engineering-refactor.md
  > （实施中，M0-M4 与 M6 已落地）以 Loop Engineering 范式重构 Loom 编排核心：已拆分 `CommandRun` intent 与状态推进边界，落地 Rust Loop Engine、implement validation/repair 回路、context builder、session resume、compact memory 和统一 trace/timeline；M6 已完成 timeline canary、headless real-agent repair-loop canary、真实桌面 UI Auto repair canary 与 `pnpm dogfood:verify -- --strict` 机器校验。worktree 隔离 + verifier sub-agent + L1/L2/L3 自主化列为可选战略里程碑。

## 2026-06-24

- 17:56-testing-cockpit-redesign.md
  > （已实施 M0–M4）把 Testing 阶段改造为人机协同调试驾驶舱：dev-server 终端改用 PTY（portable-pty）+ xterm.js（真彩色/选区/复制），终端槽位每项目可配置 N 个并持久化（取代硬编码 frontend/backend）；选中终端文本一键投喂 agent；Debug agent 改为可在阶段内真正调起修复 run 的对话（复用 startCommandRun + append_feedback）；落地 Auto/Manual 与布局重排。已评估并排除 tmux。

## 2026-06-12

- 10:46-workflow-stage-navigation.md
  > （已实施）解耦"任务所处阶段"与"用户查看阶段"：新增前端 viewedStage 与统一 WorkflowStageId，让 header 步骤条可点击回看历史阶段；只读边界覆盖 PlanningTimeline / SessionPane / TestingPane 的所有状态变更入口，同时补看板 breadcrumb/sidebar 双入口并清理 Board 假数据。

## 2026-06-11

- 16:05-planning-live-output.md
  > （已实施，v3）针对时间线实测反馈：进度改走双 CLI 官方结构化事件流（claude stream-json + codex exec --json，hook 方案评估后排除），agent 行内嵌实时 tail 与执行日志；每次调用绑定原生 session（记录 session id 并提供可复制的 resume 命令，在 codex/claude 原生工具中可恢复同一会话）；失败行前置具体原因并支持打开完整日志与超时 partial 输出；超时预算 240s 提至 480s。

- 11:15-planning-v2-timeline.md
  > （已实施）基于实测反馈二次重构计划功能：计划页改为按轮次分组的单列时间线工作台并移除右侧摘要面板，互评自动纳入"起草→互评→合成"流水线且结论参与合成，Agent 失败分类后自动重试一次并支持单 Agent 手动重跑，计划 HTML 新增应用内 WebviewWindow 查看器与外部浏览器双入口。

## 2026-06-10

- 17:07-planning-redesign.md
  > 重设计计划功能：多本地 Agent 并行（复用 tauri::async_runtime::spawn，零新依赖）产出基于项目代码的结构化候选计划，由合成 Agent 在互评前融合最终计划，并用安全的 Rust 渲染器生成自包含可视化 HTML，同时重构计划页为进度卡 + 候选 Tab + 渲染预览的工作台。

## 2026-06-05

- 18:47-redesign-impl.md
  > 把 .designs/redesign-2026-06 新 IA 与视觉落到现有 Tauri+React 应用：前端重构覆盖项目侧栏、计划聊天室、loom/speaker Linear 看板、状态化任务详情、多终端测试、6 页设置和 token 迁移，并补闭环后端命令、日志分桶、主 Agent 持久化、Tauri devUrl/preview 修复、真实桌面交互验证、command runner 真实进程闭环 smoke、Codex/Claude 真实 CLI smoke、Amp paid-credits 失败路径识别，以及 `pnpm test` / `pnpm smoke` / `pnpm smoke:interaction` / `pnpm smoke:visual` 自我验收路径。

## 2026-05-13

- 09:02-final-shape-roadmap.md
  > 重新规划 Loom 最终形态的剩余功能路线，并将下一步实施重点收敛到 Agent 配置闭环、Review、调试修复、权限审计和任务总结。

## 2026-05-11

- 17:52-real-cli-agent-adapter.md
  > 已实施第一阶段真实 CLI adapter，并在 2026-05-12 补齐真实 CLI smoke、计划确认流程、`docs/plans/YYYY-MM-DD/HH:mm-xxx.md` 输出和多轮前端/Rust 夜间验证记录。

## 2026-05-09

- 15:24-planning-discussion-mvp.md
  > 已完成计划讨论 MVP，并在真实 CLI adapter 切片中补齐 Codex、Claude Code 与 Amp planning 调用。
- 14:01-functional-core.md
  > 将 Loom 从静态 UI 和 spike 验证推进到可登记项目、配置 Agent、创建任务、运行验证命令并持久化日志的功能内核。
- 12:20-ui-refactor.md
  > 基于 Option 4 设计方案重构 Loom MVP 前端 UI，搭建支持深浅主题的高保真左右分栏工作台。
- 10:42-mvp.md
  > 定义 Tauri 桌面端 MVP 的端到端开发闭环，包括多 Agent 规划、实施 Review、调试验收和修复循环。
