# opcode（原 Claudia）

[winfunc/opcode](https://github.com/winfunc/opcode) @ [`c24004d`](https://github.com/winfunc/opcode/tree/c24004d3bbc910bd30b49d402daec254dac26ab2)（2026-11-06）· 22.5k ★ · Tauri 2 + React，Rust 后端约 1.2 万行 · AGPL-3.0

## 定位

只服务 Claude Code 的桌面 GUI。以 `~/.claude/projects/` 中的原生会话文件为数据源，增加自定义 Agent、用量统计、MCP 管理和会话检查点。

## 架构

- 每次发送启动一个 `claude -p <prompt> --output-format stream-json --verbose` 子进程，续聊用 `-c`，恢复用 `--resume <id>`。[claude.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/commands/claude.rs#L1239-L1248)
- 三种启动都固定带 `--dangerously-skip-permissions`，GUI 没有工具审批。
- 进程注册表在内存中记录 run ID、PID 和实时输出，提供停止和清理。[registry.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/process/registry.rs)
- SQLite 只存自定义 Agent、Agent 运行记录和设置；会话历史直接读 Claude 的 JSONL。[agents.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/commands/agents.rs#L228)
- 可选 Axum Web 服务，用 REST + WebSocket 镜像桌面命令，供手机浏览器访问。[web_server.design.md](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/web_server.design.md)

## 功能清单

| 功能 | 说明 | 对 Loom |
|---|---|---|
| 项目与会话浏览 | 扫描 `~/.claude/projects/`，按项目列出历史会话、首条消息和时间，可续聊 | 可借鉴：导入 CLI 中已有的原生会话 |
| 自定义 Agent（CC Agents） | 名称、图标、系统提示、模型、读写/网络权限；保存为 `.opcode.json`，可导入导出 | 可借鉴：「预设任务」模板 |
| 后台运行与执行历史 | Agent 在独立进程运行，记录日志、用时和 token | 已有（loomd 后台回合、`run watch`） |
| 用量与花费统计 | 解析 JSONL 中的 usage，按模型、项目、日期汇总并按价格表估算成本 | 可借鉴 |
| MCP 管理 | 列表、添加、导入 Claude Desktop 配置、连通测试 | 不适用于当前范围；Loom Chat 刻意关闭 MCP |
| 检查点与时间线 | 任意消息处建检查点，分支时间线、恢复、从检查点分叉、检查点间 diff | 可借鉴（实现方式需改，见下） |
| CLAUDE.md 编辑 | 扫描项目中的 CLAUDE.md，内置编辑和预览 | 可借鉴：项目说明文件入口 |
| Slash 命令管理 | 读取并编辑自定义 slash 命令 | 不适用 |
| Web 远程模式 | 浏览器/手机访问同一后端 | 暂不适用 |

## 值得参考的实现

- **检查点数据模型**：`Checkpoint` 带 `message_index`、`parent_checkpoint_id` 和 token、修改文件数等元数据，天然形成树。[checkpoint/mod.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/checkpoint/mod.rs)
- **用量解析**：遍历 JSONL，用消息哈希去重后按模型计价。[usage.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/commands/usage.rs#L252)

## 不宜照搬

- 检查点创建时递归读取项目中所有非隐藏文件并保存完整内容，大仓库代价高，也不感知 git。[manager.rs](https://github.com/winfunc/opcode/blob/c24004d3bbc910bd30b49d402daec254dac26ab2/src-tauri/src/checkpoint/manager.rs#L188-L240) Loom 若做回退，更适合基于 git（临时提交、stash 或 worktree）。
- 默认跳过全部权限，与 Loom「问我」默认档相反。
