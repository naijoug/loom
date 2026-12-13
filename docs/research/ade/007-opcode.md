# opcode（原 Claudia）

[winfunc/opcode](https://github.com/winfunc/opcode) @ [`c24004d`](https://github.com/winfunc/opcode/tree/c24004d3bbc910bd30b49d402daec254dac26ab2)（2026-11-06）· 22.5k ★ · Tauri 2 + React，Rust 后端约 1.2 万行 · AGPL-3.0

## 定位

只服务 Claude Code 的桌面 GUI。以 `~/.claude/projects/` 中的原生会话文件为数据源，增加自定义 Agent、用量统计、MCP 管理和会话检查点。

## 从检查点恢复会删掉哪些文件

会话时间线既可查看检查点，也可从某一节点另开分支。要把文件带回过去，需要知道当时哪些路径存在、哪些已删除，仅保存对话内容无法回答这个问题。

管理器跟踪消息与文件变化，快照记录删除标记。恢复时先从非删除项构造应存在的文件集合，再比对当前跟踪到的路径，处理目标时刻尚不存在的文件。存储层分开读写检查点与时间线。

**Loom 验收建议**　回退确认页分别预览覆盖、恢复和删除。用回合中新建的文件与用户后来编辑过的文件测试，遇到后者应先暴露冲突。

文档与实现　[README.md](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/README.md) · [manager.rs L452](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/checkpoint/manager.rs#L452) · [storage.rs L46](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/checkpoint/storage.rs#L46)

[检索该产品的文档](../sources.html#a07) · [按功能对照](../README.md)

## 底层与通信

| 底层 | 实现 |
|---|---|
| U1 客户端 | Tauri 2 + React |
| U2 后台 | 无独立后台，Tauri Rust 端直接拉起子进程 |
| U3 与本机 Agent 的通信 | 每次发送启动 `claude -p … --output-format stream-json` |
| U4 / U5 状态与审批 | 只读流事件；固定跳过权限，没有审批 |
| U6 客户端与后台 | Tauri IPC；可选 REST + WebSocket |
| U7 存储 | SQLite + 直接读 `~/.claude/projects/` |

### 实现细节

- 每次发送启动一个 `claude -p <prompt> --output-format stream-json --verbose` 子进程，续聊用 `-c`，恢复用 `--resume <id>`。[claude.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/commands/claude.rs#L1239-L1248)
- 三种启动都固定带 `--dangerously-skip-permissions`，GUI 没有工具审批。
- 进程注册表在内存中记录 run ID、PID 和实时输出，提供停止和清理。[registry.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/process/registry.rs)
- SQLite 只存自定义 Agent、Agent 运行记录和设置；会话历史直接读 Claude 的 JSONL。[agents.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/commands/agents.rs#L228)
- 可选 Axum Web 服务，用 REST + WebSocket 镜像桌面命令，供手机浏览器访问。[web_server.design.md](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/web_server.design.md)

## 基础功能

✓ 具备 · 部分 · ✗ 不具备 · — 不适用 · ？ 未核实。

| 编码 | 基础功能 | 本产品 | 相关功能与说明 | 对 Loom |
|---|---|---|---|---|
| B1 | 接入多个 Agent | ✗ 仅 Claude | — | — |
| B2 | 会话管理 | ✓ | — | — |
| B3 | 结构化消息流 | ✓ | — | — |
| B4 | 工具审批与权限档位 | ✗ 跳过权限 | — | — |
| B5 | 多会话并行 | ✓ | **后台运行与执行历史**：Agent 在独立进程运行，记录日志、用时和 token | 已有（loomd 后台回合、`run watch`） |
| B6 | 项目 / 工作区 | ✓ | — | — |
| B7 | 模型选择 | ✓ | — | — |
| B8 | 内置终端 | ✗ | — | — |

## 附加功能

「也具备的产品」按 [功能报告](../ade-feature-report.md#5-附加功能哪些产品具备) 的编号列出。

| 编码 | 功能 | 说明 | 也具备的产品 | 对 Loom |
|---|---|---|---|---|
| A08、A07 | **检查点与时间线**（A08 检查点与回退；A07 分叉、编辑早先消息） | 任意消息处建检查点，分支时间线、恢复、从检查点分叉、检查点间 diff | A08：001、010、018；A07：001、005、006、011、012、018 | 可借鉴（实现方式需改，见下） |
| A14 | **用量与花费统计**（A14 用量与额度） | 解析 JSONL 中的 usage，按模型、项目、日期汇总并按价格表估算成本 | A14：001、002、010、013、014、015、017、019 | 可借鉴 |
| A17 | **项目与会话浏览**（A17 导入 / 发现原生 CLI 会话） | 扫描 `~/.claude/projects/`，按项目列出历史会话、首条消息和时间，可续聊 | A17：012、018、019 | 可借鉴：导入 CLI 中已有的原生会话 |
| A19 | **CLAUDE.md 编辑**（A19 项目知识与规格） | 扫描项目中的 CLAUDE.md，内置编辑和预览 | A19：013、014、017 | 可借鉴：项目说明文件入口 |
| A29 | **MCP 管理**（A29 MCP 与技能管理） | 列表、添加、导入 Claude Desktop 配置、连通测试 | A29：002、003、010、012、013 | 不适用于当前范围；Loom Chat 刻意关闭 MCP |
| A29 | **Slash 命令管理**（A29 MCP 与技能管理） | 读取并编辑自定义 slash 命令 | A29：002、003、010、012、013 | 不适用 |
| A30 | **自定义 Agent（CC Agents）**（A30 自定义 Agent、预设） | 名称、图标、系统提示、模型、读写/网络权限；保存为 `.opcode.json`，可导入导出 | A30：010、016 | 可借鉴：「预设任务」模板 |
| A33 | **Web 远程模式**（A33 远程、Web、手机访问） | 浏览器/手机访问同一后端 | A33：001、003、004、005、006、008、010、011、012、013、014、015、017 | 暂不适用 |

## 值得参考的实现

- **检查点数据模型**：`Checkpoint` 带 `message_index`、`parent_checkpoint_id` 和 token、修改文件数等元数据，天然形成树。[checkpoint/mod.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/checkpoint/mod.rs)
- **用量解析**：遍历 JSONL，用消息哈希去重后按模型计价。[usage.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/commands/usage.rs#L252)

## 不宜照搬

- 检查点创建时递归读取项目中所有非隐藏文件并保存完整内容，大仓库代价高，也不感知 git。[manager.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/checkpoint/manager.rs#L188-L240) Loom 若做回退，更适合基于 git（临时提交、stash 或 worktree）。
- 默认跳过全部权限，与 Loom「问我」默认档相反。
