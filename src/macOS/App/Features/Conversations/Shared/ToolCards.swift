import LoomCore
import SwiftUI

/// Tool activity of a turn: consecutive tools collapse into one group with a plain summary
/// ("读取 2 个文件 · 运行 1 条命令"); each row names the real command or path and opens its details.

/// What a tool did, for icons and summaries. Agents name the same action differently.
enum ToolKind: Equatable {
  case command, read, search, edit, web, other

  init(_ name: String) {
    switch name {
    case "commandExecution", "Bash", "execute", "command", "BashOutput", "KillShell": self = .command
    case "read", "Read", "NotebookRead", "imageView": self = .read
    case "search", "listFiles", "Grep", "Glob", "LS", "find": self = .search
    case "fileChange", "file change", "Edit", "MultiEdit", "Write", "NotebookEdit", "edit", "delete",
      "move":
      self = .edit
    case "webSearch", "WebSearch", "WebFetch", "fetch": self = .web
    default: self = .other
    }
  }

  var icon: String {
    switch self {
    case .command: "terminal"
    case .read: "doc.text"
    case .search: "magnifyingglass"
    case .edit: "pencil"
    case .web: "globe"
    case .other: "wrench.and.screwdriver"
    }
  }

  func summary(_ count: Int) -> String {
    switch self {
    case .command: "运行 \(count) 条命令"
    case .read: "读取 \(count) 个文件"
    case .search: count == 1 ? "搜索 1 次" : "搜索 \(count) 次"
    case .edit: "编辑 \(count) 个文件"
    case .web: "访问网页 \(count) 次"
    case .other: "使用 \(count) 个工具"
    }
  }
}

extension ToolEvent {
  var kind: ToolKind { ToolKind(name) }

  /// Localized verb for one row. Unknown tool names keep the agent's own label.
  var title: String {
    switch name {
    case "Write": return "写入"
    case "listFiles", "LS": return "列出文件"
    case "TodoWrite", "todoList": return "更新待办"
    case "Task", "Agent": return "子任务"
    case "mcpToolCall": return "MCP 工具"
    case "collabToolCall": return "协作工具"
    case "tool", "tool result": return "工具活动"
    default: break
    }
    switch kind {
    case .command: return "运行"
    case .read: return "读取"
    case .search: return "搜索"
    case .edit: return "编辑"
    case .web: return name == "WebFetch" || name == "fetch" ? "打开网页" : "搜索网页"
    case .other: return name
    }
  }
}

/// How the user answered an approval for this tool, folded in from the timeline notice.
struct ApprovalNote: Equatable {
  let allowed: Bool?
  let label: String

  init(_ notice: String) {
    switch notice {
    // Snapshots from an older daemon use the two-part labels.
    case "已允许", "允许 · 已送达": (allowed, label) = (true, "已允许")
    case "已拒绝", "拒绝 · 已送达": (allowed, label) = (false, "已拒绝")
    case _ where notice.hasPrefix("允许 · "): (allowed, label) = (true, notice)
    case _ where notice.hasPrefix("拒绝 · "): (allowed, label) = (false, notice)
    case "审批 · 等待审批": (allowed, label) = (nil, "等待审批")
    case "审批 · 已过期": (allowed, label) = (nil, "审批未处理，已失效")
    default: (allowed, label) = (nil, notice)
    }
  }
}

struct ToolItem: Identifiable {
  let id: Int
  var tool: ToolEvent
  var approval: ApprovalNote?

  var denied: Bool { approval?.allowed == false && tool.state != .succeeded }
  var running: Bool { tool.state == .running && !denied }
}

/// One answer piece: text, a run of tools, or a notice such as a plan.
enum TurnSegment: Identifiable {
  case text(Int, String)
  case tools(Int, [ToolItem])
  case notice(Int, String)

  var id: Int {
    switch self {
    case .text(let id, _), .tools(let id, _), .notice(let id, _): id
    }
  }

  /// Merges tools that follow each other, across blank text, and attaches approval notices
  /// to the tool they answered: agents report the tool first, then ask.
  static func build(_ blocks: [TurnSnapshot.Block]) -> [TurnSegment] {
    var result = [TurnSegment]()
    var orphan: ApprovalNote?
    for block in blocks {
      if let text = block.text {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
        result.append(.text(block.id, text))
      } else if let marker = block.marker, let tool = marker.tool {
        let item = ToolItem(id: marker.id, tool: tool, approval: orphan)
        orphan = nil
        if case .tools(let id, var items)? = result.last {
          items.append(item)
          result[result.count - 1] = .tools(id, items)
        } else {
          result.append(.tools(marker.id, [item]))
        }
      } else if let marker = block.marker, let notice = marker.notice {
        if marker.isApproval {
          let note = ApprovalNote(notice)
          if case .tools(let id, var items)? = result.last, !items.isEmpty {
            items[items.count - 1].approval = note
            result[result.count - 1] = .tools(id, items)
          } else {
            orphan = note
          }
          continue
        }
        result.append(.notice(marker.id, notice))
      }
    }
    if let orphan { result.append(.notice(-1_000_000, orphan.label)) }
    return result
  }
}

/// Consecutive tools. One tool shows as a single row; more collapse behind a summary
/// that opens on click and stays open while a tool in it is still running.
struct ToolGroup: View {
  let items: [ToolItem]
  @State private var override: Bool?
  private var running: Bool { items.contains(where: \.running) }
  private var expanded: Bool { override ?? running }

  private var summary: String {
    var order = [ToolKind]()
    var counts = [ToolKind: Int]()
    for item in items {
      if counts[item.tool.kind] == nil { order.append(item.tool.kind) }
      counts[item.tool.kind, default: 0] += 1
    }
    return order.map { $0.summary(counts[$0]!) }.joined(separator: " · ")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if items.count == 1 {
        ToolRow(item: items[0])
      } else {
        Button { withAnimation(.snappy(duration: 0.18)) { override = !expanded } } label: {
          HStack(spacing: 8) {
            Image(systemName: "chevron.right")
              .font(.system(size: 9, weight: .bold))
              .rotationEffect(.degrees(expanded ? 90 : 0))
              .foregroundStyle(Palette.text3)
              .frame(width: 14)
            Text(summary).font(Typo.caption.weight(.medium)).foregroundStyle(Palette.text2)
              .lineLimit(1)
            Spacer(minLength: 4)
            GroupStatus(items: items)
          }
          .padding(.horizontal, 10).frame(minHeight: 30)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tool-group")
        .accessibilityValue(expanded ? "已展开" : "已收起")
        if expanded {
          Divider().overlay(Palette.line)
          ForEach(items) { ToolRow(item: $0, nested: true) }
        }
      }
    }
    .background(Palette.sunken, in: RoundedRectangle(cornerRadius: 8))
    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.line))
  }
}

private struct GroupStatus: View {
  let items: [ToolItem]
  var body: some View {
    let failed = items.filter { $0.tool.state == .failed && !$0.denied }.count
    let denied = items.filter(\.denied).count
    let total = items.compactMap(\.tool.duration).reduce(0, +)
    HStack(spacing: 6) {
      if items.contains(where: \.running) {
        RunningDots(tint: Palette.text2, size: 3)
        Text("进行中")
      } else {
        if denied > 0 { Text("已拒绝 \(denied) 项").foregroundStyle(Palette.text2) }
        if failed > 0 { Text("\(failed) 项失败").foregroundStyle(Palette.danger) }
        if total >= 1 { Text(TurnMetrics.duration(total)).monospacedDigit() }
        if failed == 0 && denied == 0 {
          Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
            .foregroundStyle(Palette.success)
        }
      }
    }
    .font(Typo.caption)
    .foregroundStyle(Palette.text3)
  }
}

/// One tool: verb, the command or path it touched, and its outcome. Click for details.
struct ToolRow: View {
  let item: ToolItem
  var nested = false
  @State private var expanded = false
  private var tool: ToolEvent { item.tool }

  private var status: (String, Color)? {
    if item.denied { return ("已拒绝", Palette.text2) }
    switch tool.state {
    case .running: return ("进行中", Palette.warning)
    case .succeeded: return nil
    case .failed: return (tool.exitCode.map { "失败 · 退出码 \($0)" } ?? "失败", Palette.danger)
    case .unknown: return ("结果未知", Palette.text2)
    case .missing: return ("未返回结果", Palette.text2)
    }
  }
  private var icon: (String, Color) {
    if item.denied { return ("hand.raised", Palette.text2) }
    switch tool.state {
    case .failed: return ("exclamationmark.circle", Palette.danger)
    case .unknown, .missing: return ("questionmark.circle", Palette.text3)
    default: return (tool.kind.icon, Palette.text2)
    }
  }
  private var details: String {
    var lines = [String]()
    if let target = tool.target { lines.append(target) }
    if let changes = tool.changes { lines.append("工具报告 · " + changes) }
    if let code = tool.exitCode { lines.append("退出码 \(code)") }
    if let approval = item.approval { lines.append(approval.label) }
    if let output = tool.output, !output.isEmpty { lines.append(output) }
    if tool.truncated { lines.append("预览已截断") }
    if lines.isEmpty { lines.append("没有可显示的详情。Loom 只保存命令、路径和结果摘要。") }
    return lines.joined(separator: "\n")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Button { expanded.toggle() } label: {
        HStack(spacing: 8) {
          if item.running {
            RunningDots(tint: Palette.warning, size: 3).frame(width: 14)
          } else {
            Image(systemName: icon.0).font(.system(size: 11)).foregroundStyle(icon.1)
              .frame(width: 14)
          }
          Text(tool.title).font(Typo.caption.weight(.medium)).foregroundStyle(Palette.text)
            .lineLimit(1).fixedSize()
          if let target = tool.target {
            Text(target).font(Typo.monoSmall).foregroundStyle(Palette.text2)
              .lineLimit(1).truncationMode(.middle)
              .help(target)
          }
          if let changes = tool.changes, tool.kind == .edit {
            Text(changes).font(Typo.caption).foregroundStyle(Palette.text3).lineLimit(1)
          }
          Spacer(minLength: 4)
          if let duration = tool.duration, duration >= 1 {
            Text(TurnMetrics.duration(duration)).monospacedDigit().foregroundStyle(Palette.text3)
          }
          if let status { Text(status.0).foregroundStyle(status.1).lineLimit(1).fixedSize() }
        }
        .font(Typo.caption)
        .frame(minHeight: 18)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("tool-card-\(tool.id)")
      .accessibilityValue(expanded ? "已展开" : "已收起")
      if expanded {
        HStack(alignment: .top) {
          Text(details).font(Typo.monoSmall).foregroundStyle(Palette.text2).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
          Button { copyToPasteboard(details) } label: { Image(systemName: "doc.on.doc") }
            .buttonStyle(IconButtonStyle(size: 22)).help("复制工具摘要").accessibilityLabel("复制工具摘要")
        }
        .padding(.leading, 22)
      }
    }
    .padding(.horizontal, 10).padding(.vertical, 7)
  }
}

/// Tool names of turns recorded before the rich timeline, behind a toggle.
struct ToolActivity: View {
  let tools: ToolActivitySummary
  private var title: String { tools.count.map { "\($0) 次工具调用" } ?? "工具活动" }
  @Binding var open: Bool
  var body: some View {
    Button {
      withAnimation(.snappy(duration: 0.2)) { open.toggle() }
    } label: {
      HStack(spacing: 5) {
        Image(systemName: "wrench.and.screwdriver").font(.system(size: 10, weight: .semibold))
        Text(title)
        Image(systemName: "chevron.down")
          .font(.system(size: 8, weight: .bold))
          .rotationEffect(.degrees(open ? 180 : 0))
      }
      .font(Typo.caption)
      .foregroundStyle(open ? Palette.text : Palette.text2)
      .padding(.horizontal, 8)
      .frame(height: 20)
      .background(Palette.hover, in: RoundedRectangle(cornerRadius: 5))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(title)
  }
}

struct ToolList: View {
  let tools: [String]
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      ForEach(Array(tools.enumerated()), id: \.offset) { index, tool in
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text("\(index + 1)").font(Typo.monoSmall).foregroundStyle(Palette.text3)
            .frame(width: 16, alignment: .trailing)
          Text(tool).font(Typo.monoSmall).foregroundStyle(Palette.text2).textSelection(.enabled)
        }
      }
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
  }
}
