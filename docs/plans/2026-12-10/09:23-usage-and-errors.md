# 每回合用量、耗时与错误归类

2026-12-10 · 计划，未实施。对应 [ADE 路线图](08:50-ade-roadmap.md) 的 1.4–1.5（A14、A15）。三份优先计划中的第二份，与 [注意力与通知](09:23-attention-notifications.md) 互不依赖，可以并行。

## 1. 目标

1. 每个回合显示耗时和 token 用量：输入、缓存读、缓存写、输出、推理。Claude 另显示费用；有上下文窗口数据时显示上下文占用。对话头部显示累计值。
2. 失败回合不再只显示一行英文说明，而是显示一个明确的类别，附中文说明和处理按钮：
   - 未登录 → 「打开终端登录」。
   - 鉴权失败 → 「打开 Agent 设置」。
   - 额度或限流 → 提示稍后重试。
   - 网络 → 「重试」。
   - 找不到 CLI、CLI 过旧 → 「运行诊断」。
3. CLI 的 `--json` 输出包含同样的字段。

不在范围内：
- 账户额度面板（Codex `account/rateLimits/read`）。等本计划的数据稳定后再做。
- 价格表。Loom 不自己估算费用，只显示 Agent 报告的数字。
- 跨对话的统计报表。

## 2. 现状（已核实）

- **回合记录**：
  - `turns` 只有 `id, conversation, request, question, answer, status, detail`，没有时间（`src/Core/LoomCore/Store.swift:144`）。
  - `Turn` 结构体相同，另带 `tools`（`Store.swift:54`）。
- **适配器到 Service**：
  - 适配器通过 `Update` 上报，取值为 `runtime`、`model`、`replay`、`text`、`tool`（`Adapters.swift:4`）。
  - `Service.swift:165-188` 把它们写成 `events`。
  - 回合结束时写入 `finished` 事件和 `turns.status/detail`（`Service.swift:217-230`）。
- **Codex**：
  - `Adapters.swift:215-248` 的事件循环只处理 `item/agentMessage/delta`、`item/started|completed`、`turn/completed`，其余忽略。
  - 本机 0.175.0 的 schema 中，`thread/tokenUsage/updated` 的参数为 `{threadId, turnId, tokenUsage: {last, total, modelContextWindow?}}`。`last` 和 `total` 都是 `TokenUsageBreakdown`，字段为 `inputTokens`、`cachedInputTokens`、`cacheWriteInputTokens`、`outputTokens`、`reasoningOutputTokens`、`totalTokens`。
- **Claude**：
  - `Adapters.swift:419-432` 读取 `result` 事件，只用了 `result`、`subtype`、`is_error`。
  - 该事件里还带有 `usage`、`total_cost_usd`、`duration_ms`，字段的确切含义（单回合还是累计）要以真实回合为准。
  - fixture `src/TestSupport/Fixtures/claude` 的 `result` 不含用量字段。
- **错误**：
  - `safeDiagnostic`（`Transport.swift:182`）把原文映射成五个英文类别字符串，共有 8 处调用。
  - stderr 在 `PipeInbox.swift:41` 按块分类，后一块会覆盖前一块。一个具体类别（如「未登录」）可能被随后一块的「Agent reported an error」覆盖。
  - 失败时 `turns.detail = error.localizedDescription`（`Service.swift:208`），界面在 `ConversationView.swift:277` 原样显示。
- **兼容**：`Turn` 是 `Codable` 结构体，新增可选字段时，旧版数据缺少该键也能解码（合成的 `Codable` 对可选值使用 `decodeIfPresent`）。

## 3. 设计

### 3.1 数据

新表 `turn_metrics`，按 `migrateResearchRequests` 的写法检测，然后在事务中创建：

```sql
CREATE TABLE turn_metrics(turn TEXT PRIMARY KEY REFERENCES turns(id),
  started REAL NOT NULL, finished REAL,            -- Unix 秒
  input INTEGER, cached INTEGER, cacheWrite INTEGER, output INTEGER, reasoning INTEGER,
  contextWindow INTEGER, costMicros INTEGER,       -- 费用以百万分之一美元存整数
  errorKind TEXT)
```

- 回合开始时，在插入 `turns` 的同一事务里写入 `started`。
- 回合结束时，在写终态的同一事务里写入 `finished` 和 `errorKind`。
- 用量在收到时用 upsert 写入，回合中途也能看到。
- 旧回合没有这一行，界面不显示。

LoomCore 公开类型：

```swift
public struct TurnMetrics: Codable, Equatable {
  public let started: Double, finished: Double?
  public let input, cached, cacheWrite, output, reasoning, contextWindow: Int?
  public let costMicros: Int?
}
public enum ErrorKind: String, Codable {
  case notLoggedIn, auth, quota, network, missingCLI, outdatedCLI, model, emptyAnswer, agent
}
// Turn 新增：public let metrics: TurnMetrics?；public let errorKind: ErrorKind?
```

`turnSlice` 左连接 `turn_metrics` 取出这两个字段。`turn.list` 的线上格式只多了两个可选键。

### 3.2 采集

- **`Update` 新增 `.usage(UsageSample)`**：`UsageSample` 的字段与 `TurnMetrics` 的计数字段相同，每个字段都是可选的。Service 收到后与当前值合并，用 upsert 写入。
- **Codex**：
  - 处理 `thread/tokenUsage/updated`，只接受本线程、本回合的通知。
  - 每回合用量 = 回合内最后一次的 `total` 减去回合开始前最后一次的 `total`。适配器在 `thread/start|resume` 之后保存基线；没有基线时，退化为累加 `last`。
  - `modelContextWindow` 与最后一次 `last.inputTokens` 用于计算上下文占用。
  - 计算规则是推断，任务 1 用真实回合的日志确认后再固定。
- **Claude**：
  - 从 `result` 事件读取 `usage.input_tokens`、`cache_read_input_tokens`、`cache_creation_input_tokens`、`output_tokens`，以及 `total_cost_usd`。
  - 进程复用时，同一进程连续两回合的数值是单回合的还是累计的，由任务 1 实测决定：累计的就减去上一回合的值。
- **OpenCode 与 ACP**：
  - 协议里带用量（ACP 的 `usage_update` 或 `session/prompt` 响应中的 `usage`）就记录，没有就只记耗时。
  - 不为它们单独做适配。

### 3.3 错误归类

- `safeDiagnostic` 改为返回 `(kind: ErrorKind, message: String)`。现有的英文 `message` 保持不变，因为 `detail` 和已有测试依赖它。增加的规则：
  - `command not found` 或 `ENOENT` → `missingCLI`。
  - `unknown option`、`unexpected argument`、`unsupported protocol` → `outdatedCLI`。
  - `model not found`、`invalid model` → `model`。
- `LoomError` 增加可选的 `kind`。Service 在 `catch` 中取出 kind 写入 `turn_metrics.errorKind`。
  - `Agent returned an empty answer` 归为 `emptyAnswer`。
  - 其余没有 kind 的错误归为 `agent`。
- `PipeInbox` 的 stderr 分类改为「只升级、不降级」：已有具体类别时，`agent` 不覆盖它。
- 取消、超时、中断已经是独立状态，不算错误，不写 `errorKind`。

### 3.4 界面与 CLI

- **`TurnFooter`**（`ConversationView.swift:266`）：
  - 已完成的回合显示一行灰字，例如「38 秒 · 输入 12.4k（缓存 9.1k）· 输出 1.2k · $0.04」。没有的数据不显示。
  - 运行中的回合显示秒数（已有 `RunningDots` 的秒数，改为基于 `started`，这样重新打开 App 后也正确）。
- **`ConversationHeader`**：显示对话累计 token 和费用。有上下文窗口数据时，显示一个细进度条，悬停显示具体数值。
- **失败回合**：
  - `detail` 上方显示中文标题，例如「Codex 未登录」。
  - 右侧显示一个按钮：
    - `notLoggedIn` → 打开终端页，预选该 Agent，并填入登录命令（如 `codex login`），由用户自己按回车。
    - `auth`、`model`、`missingCLI`、`outdatedCLI` → 打开设置页，定位到该 Agent，并自动运行 `agent.doctor`。
    - `network`、`quota`、`agent`、`emptyAnswer` → 使用现有的重试。
- **CLI**：
  - `loom chat show --json` 输出 `metrics` 和 `errorKind`。
  - 文本输出在每回合末尾加一行用量，格式与界面相同。

## 4. 任务

| # | 结果 | 位置 | 依赖 | 验证 |
|---|---|---|---|---|
| 1 | 录制协议片段：Codex 与 Claude 各发两回合（同一进程），保存用量相关的原始 JSON 行，去掉提示词与回答内容 | `src/TestSupport/Fixtures/recordings/`（新目录） | — | 记录账号和模型；确认 Codex 的 `last`/`total` 与 Claude `usage` 的含义，写进本计划第 6 节 |
| 2 | `turn_metrics` 表与迁移、`TurnMetrics`、`ErrorKind`、`Turn` 新字段、`turnSlice` 连接 | `Store.swift` | — | `StoreTests`：新库与旧库升级；旧回合 `metrics == nil` |
| 3 | `Update.usage` 与 Service 写入；开始和结束时间 | `Adapters.swift`、`Service.swift` | 2 | 用 fixture 的回合断言 `started < finished` |
| 4 | Codex 与 Claude 用量解析；更新 fixture，让它输出录制的字段 | `Adapters.swift`；`Fixtures/codex`、`Fixtures/claude` | 1、3 | 解析的单元测试用任务 1 的录制；`scripts/p1-acceptance.py` 断言回合有 `metrics.output` |
| 5 | `safeDiagnostic` 返回类别、`LoomError.kind`、stderr 只升级不降级、`errorKind` 落库 | `Transport.swift`、`PipeInbox.swift`、`Service.swift` | 2 | 表驱动测试：每类至少两条样例原文；`PipeInboxTests` 增加覆盖顺序 |
| 6 | 回合页脚、对话头部累计、失败卡片与按钮 | `ConversationView.swift`；按钮跳转用 `Workspace` 现有的页面切换 | 3、5 | 截图 `.designs/usage-errors/`：成功回合、失败回合（fixture 的 `fixture failure` 改为未登录原文） |
| 7 | CLI 输出 | `src/macOS/CLI/main.swift` | 3、5 | `scripts/smoke.py` 解析 `--json` |
| 8 | 文档 | `docs/architecture/data.md`（`turn_metrics`）、`runtime.md`（`Update.usage`、错误类别） | 全部 | 链接检查 |

每个任务完成后运行 `swift test`、`swift build`、`scripts/debug.sh build`。任务 4 和 6 还要各跑一次真实 Codex 与 Claude 回合，记录账号、网络或权限方面的限制。

## 5. 风险

- **字段含义不稳定**：Agent CLI 升级可能改名或改变累计方式。解析时缺字段就跳过，不报错。录制文件保留 CLI 版本号，升级时重新录制并比较。
- **误分类**：关键字匹配可能把回答内容当成错误原文。只对协议错误和 stderr 分类，从不对回答文本分类（与现状一致）。
- **费用为空**：Codex 不报告费用，界面不显示，不估算。
- **回退**：`turn_metrics` 是独立的表，界面在字段为空时不显示。撤销时，删除读取代码即可，表可以留着。

## 6. 实测记录

（任务 1 完成后填写：两种 Agent 的版本、用量字段含义、同一进程连续两回合的数值关系。）
