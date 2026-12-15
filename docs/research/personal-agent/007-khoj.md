# Khoj

[khoj-ai/khoj](https://github.com/khoj-ai/khoj) @ [`ae229ca`](https://github.com/khoj-ai/khoj/tree/ae229ca894c0b80ad84664afcfdde523b5e87057)（2026-12-10）· 38.4k ★ · Python · AGPL-3.0 · 最近推送 2026-08-02

> **初查记录（2026-12-10）**　只读了 README。

## 定位

「你的 AI 第二大脑」：与本地或在线模型对话，从网络和个人文档（PDF、Markdown、org-mode、Word、Notion）中找答案，可从浏览器、Obsidian、Emacs、桌面端、手机和 WhatsApp 访问。它属于「个人知识助手」路线，以检索个人资料为主，而不是常驻执行任务；团队已另起新项目 Pipali（在用户电脑上运行的 AI coworker），本仓库 8 月后没有推送。[README.md](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/README.md)

## 功能全景与技术架构

**资料连接器 → 文本提取与索引 → 搜索或聊天 → 引用和定时结果**

| 功能 | 操作、结果与限制 | 官方资料 |
|---|---|---|
| 资料接入 | 从本地笔记、文件或 Notion 建立可搜索资料，Obsidian 等客户端可在原写作环境查询。连接器更新和新对话发生在不同时点，应先确认源是否已同步。 | [all-features](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/documentation/docs/features/all-features.md) · [notion_integration](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/documentation/docs/data-sources/notion_integration.md) · [obsidian](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/documentation/docs/clients/obsidian.md) |
| 搜索 | 输入关键词或完整问题，用文件类型、来源和范围限制候选。文本查询计算向量距离后去重，返回原文、来源和标识，方便核实命中依据。 | [search](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/documentation/docs/features/search.md) |
| 对话与联网 | 聊天可以引用个人资料，新鲜信息则可走联网检索。自定义 Agent 可以改变知识范围、模型和工具。回答页要分别标记私人材料和公开网页。 | [all-features](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/documentation/docs/features/all-features.md) · [online_search](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/documentation/docs/features/online_search.md) |
| 记忆和身份 | 该版本提供按认证用户列出、更新和删除记忆的 API。记忆记录和索引中的文档条目分别管理，移除一条个人记忆不等于删除原始资料。 | [authentication](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/documentation/docs/advanced/authentication.mdx) |
| 自动化 | 重复研究、摘要和提醒可以存为自动化任务。运行依赖可用的后端与数据源，发送到邮箱等目标时还需要投递配置。 | [automations](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/documentation/docs/features/automations.md) |

### 运行路径与状态归属

后端 API 按内容、搜索、聊天、个人记忆和自动任务分路由。解析器先生成可索引的条目，搜索层按模型和用户范围召回，聊天层组织结果。资料索引、用户记忆和会话应分别管理生命周期。

**源码入口**　[计划接口](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/src/khoj/routers/api_automation.py) · [对话接口](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/src/khoj/routers/api_chat.py) · [个人记忆](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/src/khoj/routers/api_memories.py) · [内容导入](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/src/khoj/routers/api_content.py) · [文本检索](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/src/khoj/search_type/text_search.py) · [Markdown解析](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/src/khoj/processor/content/markdown/markdown_to_entries.py)

## 检索结果如何定位回原始资料

用户从个人资料里搜一段话，可以用文件范围缩小结果。语义相关性只负责找候选，结果卡还需要给出来源、条目标识和可打开的正文。

这条文本查询路径先看是否已有问题向量，再读取搜索模型的距离阈值。数据库查询带用户、Agent、类型和距离条件，最多先取十项。整理结果时可按内容哈希或语料 ID 去重，留下原文和来源。

**Loom 验收建议**　把同一文档导入两次，再用另一个账号执行相同搜索。检查无重复卡片、无跨用户命中，点开引用能找到对应版本。

文档与实现　[search.md](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/documentation/docs/features/search.md) · [text_search.py L99](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/src/khoj/search_type/text_search.py#L99) · [text_search.py L139](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/src/khoj/search_type/text_search.py#L139) · [file_filter.py](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/src/khoj/search_filter/file_filter.py)

[检索该产品的文档](../sources.html#p07) · [官方入口](https://docs.khoj.dev) · [官网原始索引](https://docs.khoj.dev/sitemap.xml) · [按功能对照](../README.md)

## 功能

| 编码 | 本产品 | 说明 |
|---|---|---|
| B1 多模型 | ✓ | llama、qwen、gemma、gpt、claude、gemini、deepseek 等 |
| B2 IM 渠道 | 部分 | 只有 WhatsApp |
| B3 记忆 | ✓ | 认证用户可查看、编辑或删除个人记忆，独立于文档搜索 |
| B6 定时任务 | ✓ | 自动化研究，把个人简报和提醒发到邮箱 |
| A04、A05 | ✓ | 语义搜索；在个人文档上做 RAG |
| A16 | 部分 | 可创建带知识、人格、模型、工具的自定义 Agent |
| A22、A23 | ✓ | 桌面、手机 |
| A25 | ✓ | 语音输入与朗读 |
| A32 | ✓ | Web 应用；另有云服务和企业版 |

## 对 Loom

参考价值低。Loom Research 已有「只读研究 + 校验引用」，Khoj 的文档检索更偏个人笔记。可以借鉴的只有一点：Obsidian、Emacs 等编辑器插件作为入口。

## 不宜照搬

- AGPL-3.0；仓库已近 4 个月没有推送，主力转向新项目。
