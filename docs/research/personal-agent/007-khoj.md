# Khoj

[khoj-ai/khoj](https://github.com/khoj-ai/khoj) @ [`ae229ca`](https://github.com/khoj-ai/khoj/tree/ae229ca894c0b80ad84664afcfdde523b5e87057)（2026-12-10）· 38.4k ★ · Python · AGPL-3.0 · 最近推送 2026-08-02

> **初查记录（2026-12-10）**　只读了 README。

## 定位

「你的 AI 第二大脑」：与本地或在线模型对话，从网络和个人文档（PDF、Markdown、org-mode、Word、Notion）中找答案，可从浏览器、Obsidian、Emacs、桌面端、手机和 WhatsApp 访问。它属于「个人知识助手」路线，以检索个人资料为主，而不是常驻执行任务；团队已另起新项目 Pipali（在用户电脑上运行的 AI coworker），本仓库 8 月后没有推送。[README.md](https://github.com/khoj-ai/khoj/blob/ae229ca894c0b80ad84664afcfdde523b5e87057/README.md)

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
