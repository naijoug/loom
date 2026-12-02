# Learn 契约

2026-12-01 增加 Learn 自有的源码追问、按功能走读和网页学习。计划见 [Learn 实施计划](../plans/2026-10-26/19:26-learn-repo-study-module.md)，安全边界见 [安全策略](../security-policy.md#learn)，公共运行/生命周期接口见 [Agent 层契约](agent-layer.md)。命令、事件与模型样本由 `contracts/tauri-contract.json` 两端共同校验。

## 存储

研究只写入应用数据目录，不写入用户项目：

```text
<appData>/learn/studies/<studyId>/
  study.json          # Study：仓库、固定 commit、Agent/模型、语言/深度、阶段、页面清单、覆盖率、checkout 指纹
  checkout/           # 浅克隆；生成全程只读
  inventory.json      # Rust 静态清单：语言行数、manifest、README 摘录、跟踪文件
  reading.json        # 可提前阅读的 README 摘录和候选入口
  questions.json      # 版本、页 ID、行段、问题、回答及校验引用
  website.json        # 网页来源、时间、文本 SHA-256、候选仓库
  architecture.json   # 经校验的架构（schemaVersion 1）
  wiki/overview.md  wiki/architecture.md  wiki/glossary.md  wiki/modules/<moduleId>.md
  jobs/<jobId>/{job.json, prompt.md, stdout.log, stderr.log}
<appData>/learn/discover/
  workspace/          # 发现对话 Agent 的空 cwd
  runs/<runId>/{run.json, prompt.md, stdout.log, stderr.log, result.md}   # 保留最近 50 个
```

- `study.json` 原子写入；读取时把上个进程遗留的 `running` 阶段标为 `interrupted`，不自动重启。
- 同一研究同一时刻最多一个作业（进程内登记表）；删除研究前必须没有运行中的作业。
- `overview.md` / `architecture.md` 由 Rust 从 `architecture.json` 渲染；模块页与术语表由 Agent 逐页生成。

## 流水线

| 阶段 | 实现 | 超时 | 产出 |
|---|---|---|---|
| `fetch` | 加固 git 浅克隆（`--no-checkout`），`ls-tree` 校验 ≤ 20,000 文件、≤ 500 MiB 后再检出；记录 commit 与指纹 | git 600 s | `checkout/` |
| `inventory` | `git ls-files -z` + 有界扫描（跳过 > 1 MiB、二进制与依赖/构建目录） | — | `inventory.json` |
| `architecture` | Agent 只读调用；JSON 提取 → schema 与路径校验 → 失败时一次修复回合 | 30 min | `architecture.json`、渲染页、页面清单、覆盖率（< 80% 记警告） |
| `module:<id>` | 每页一次全新 Agent 调用；≥ 3 条有效源码引用，否则修复一次，保留较好结果并记警告 | 15 min | `wiki/modules/<id>.md` |
| `glossary` | 同上，≥ 1 条有效引用 | 10 min | `wiki/glossary.md` |

- 新建研究自动串联 `fetch → inventory → architecture → 全部 Level 1 模块页`；`all` 生成其余缺失模块页与术语表。
- Agent 调用经 `prepare_invocation`：`stage = Planning`、`chat_permission_mode = explore`、cwd = checkout、可选 `model`。进程归属 `ProcessOwner::Learn`，取消映射为中止；应用退出时阶段记为 `interrupted`。
- 每次 Agent 运行前后比对 checkout 指纹；发生变化则作业失败（“did not stay read-only”）。
- 执行记录保存脱敏后的调用、退出码、工具调用数；stdout/stderr 受 64 MiB / 单行 4 MiB / 200k 行限额。
- 提示词位于 `src-tauri/src/learn/prompts/`，`PROMPT_VERSION = 2` 写入研究。

## 源码引用

- Wiki Markdown 使用 `[label](loom-src:<path>#L<start>-L<end>)` 引用源码，`[title](loom-wiki:module/<id>)` 链接模块页。
- `learn_read_page` 返回逐条校验结果：`valid` / `missing`（文件不存在）/ `range`（行越界）/ `outside`（路径逃逸或 symlink）。前端把无效引用渲染为带警告样式的按钮，不静默丢弃。
- Chat 的 Markdown 不接受 `loom-src:` / `loom-wiki:` 链接；Learn、Research、Discuss 按各自契约传入链接处理器后才渲染为操作。
- `learn_read_source` 拒绝路径逃逸与任何 symlink；> 512 KiB 的文件按 2,000 行窗口读取，> 16 MiB 拒绝。引用校验与源码读取自 P6 起在共享的 `src-tauri/src/source_files.rs`（原 `learn/source.rs`），Research / Discuss 同用。

## IPC

所有命令仅限主窗口调用。

| 命令 | 参数 | 返回 |
|---|---|---|
| `learn_list_studies` | — | `{ studies: StudySummary[], storageErrors }` |
| `learn_create_study` | `{ input: { url, originStudyId?, gitRef?, agentId, model?, language: "en" \| "zh-CN", depth: "quick" \| "standard" \| "deep" } }` | `StudyDetail`；随即启动 `fetch` |
| `learn_get_study` | `{ studyId }` | `{ study, architecture? }` |
| `learn_read_page` | `{ studyId, pageId }` | `{ pageId, markdown, refs }` |
| `learn_ask` | `{studyId, input:{version,pageId,source?:{path,startLine,endLine},question}}` | 返回 jobId，与生成共用每个 study 的唯一作业位和停止入口 |
| `learn_generate` | `{ studyId, stage }`（`fetch` / `inventory` / `architecture` / `module:<id>` / `glossary` / `all`；网页为 `fetch` / `website`） | `jobId` |
| `learn_cancel_job` | `{ studyId }` | 是否有作业被取消 |
| `learn_read_job_logs` | `{ studyId, jobId, stream: stdout \| stderr \| prompt, offset? }` | `{ text, nextOffset, hasMore }` |
| `learn_list_tree` | `{ studyId, dir? }` | `TreeEntry[]` |
| `learn_read_source` | `{ studyId, path, startLine?, endLine? }` | `{ path, text, firstLine, totalLines, truncated, language }` |
| `learn_delete_study` | `{ studyId }` | — |
| `learn_github_trending` | `{ period: "day" \| "week" \| "month", language?, refresh? }` | `{ repos: GithubRepoCard[], query, fetchedAtMs, cached }`；进程内缓存 10 分钟 |
| `learn_discover_send` | `{ input: { runId, agentId, model?, language, messages: [{ role: "user" \| "assistant", text }] } }` | `{ reply, repos: GithubRepoCard[], queries, warnings }` |
| `learn_discover_cancel` | `{ runId }` | 是否有回合被取消 |

`GithubRepoCard`：`{ fullName, owner, name, url, description?, language?, stars, forks, topics, pushedAt?, createdAt?, fork, archived }`，`url` 由 Rust 生成。

发现对话（2026-11-03，见 [Learn 发现计划](../plans/2026-11-03/18:12-learn-discover.md)）：每回合一次全新 Agent 调用（`prompts/discover.md`，最近 12 条消息、≤ 16k 字符，5 分钟超时），Agent 接受内建 CLI 与 `api` 执行器；回答末尾的 ```json `{ repos, queries }` 块由 Rust 解析并从可见文本中去掉，随后至多 3 次 GitHub 搜索（具名仓库合并为一次 `repo:` 查询，搜索词至多 2 条，均按 GitHub 默认相关度排序），`repo:` 未命中的具名仓库（≤ 3 个）再经 `/repos/<名>` 补查并跟随一次改名；只返回真实存在的仓库（≤ 12 张）。改名记为提示，缺少 JSON 块、仓库未找到或搜索失败只记警告。热门列表查询为 `created:>=YYYY-MM-DD [language:X]`（含起始日，UTC）、`sort=stars`。

Agent 解析：必须已启用、可用，且适配器声明 `modelSelection`（Claude Code / Codex / OpenCode / Grok 内建适配器与直连 API `api`）；研究作业以 `needs_tools: true` 调用，直连 API 在调用准备阶段被拒绝，前端研究表单只列出四个内建 CLI；发现对话以 `needs_tools: false` 调用，可使用 `api`。模型名经 `validate_model_name` 校验后由适配器生成 `--model`。UI 不拼接 CLI 参数。

事件 `loom://learn-event`：`{ studyId, jobId?, stage, status, error? }`。`stage = "job"` 表示作业结束，`stage = "study", status = "deleted"` 表示研究已删除。前端收到任何事件后重新读取列表与当前研究。

## 前端

- 入口：左侧功能栏 Learn（⌘2，`src/shell/ActivityRail.tsx`，2026-10-27 P5 起）。Learn 首次访问后保持挂载，显示期间 Chat 容器保持挂载（隐藏），会话、草稿和活动回合不受影响。
- `src/features/learn/`：研究列表、新建表单、阶段与问题列表、作业日志、Wiki 目录（Overview / Architecture / Level 1–3 / Glossary）、架构图（SVG，节点可点击打开模块页）；源码查看器（目录浏览、行号、范围高亮）自 P6 起为共享 `components/SourceViewer`，Research / Discuss 同用。
- 新建页 `NewStudyPage.tsx`：左列为表单与 `TrendingList`，右列为 `DiscoverChat`（窗口宽度 < 1180px 时改为从窗口栏按钮打开的面板）；`RepoCard` 的“学习”填入表单 URL，标题与外链按钮在系统浏览器打开 GitHub。对话状态由 `useDiscoverChat` 保存在 `LearnPage`，打开研究再返回不丢失。
- 非 Tauri 环境显示“仅桌面可用”。DEV 专用 `?fixture=simple-chat&learnFixture=ready|empty|running|failed|error` 注入合成 API，生产构建不包含。

## 阅读、追问与网站材料

- `architecture.routes` 记录功能问题和执行步骤。每一步包含模块、输入、输出、处理说明和已校验的源码行段。旧架构缺省为空，保留原 Wiki，可在概览手动生成。阅读位置按 study 在本机记忆。
- 单次追问最多 2000 字，选区 1–80 行。版本取固定 commit 或网页文本哈希。上下文使用当前页面和同版本最近六个成功回合，回答含经校验的行号引用。缺失或失效会重试一次，仍失败时保留问题及作业状态。
- 网页使用 `fetch → website`。Rust 将正文提取到 `checkout/page.txt`，模型依据快照讲解公开功能、用户任务和可观察流程。每个 study 固定一份快照；可点击页面列出的候选仓库，在新建表单确认来源和仓库版本。生成的仓库 study 保存来源网页及快照版本。
