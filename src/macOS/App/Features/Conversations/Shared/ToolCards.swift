import LoomCore
import SwiftUI

/// Tool activity of a turn: the collapsed summary, the expandable list and each tool card.

/// Summary stays in the transcript. Disclosure is user-owned across live updates.
struct ToolCard: View {
  let tool: ToolEvent
  let expandAll: Bool
  @State private var override: Bool?
  private var expanded: Bool { override ?? expandAll }
  private var status: (String, String, Color) {
    switch tool.state {
    case .running: ("执行中", "clock", Palette.warning)
    case .succeeded: ("已完成", "checkmark.circle", Palette.success)
    case .failed: ("执行失败", "exclamationmark.circle", Palette.danger)
    case .unknown: ("结果未知", "questionmark.circle", Palette.text2)
    case .missing: ("未返回结果", "minus.circle", Palette.text2)
    }
  }
  private var name: String {
    switch tool.name {
    case "commandExecution", "Bash", "execute": "命令"
    case "fileChange", "Edit", "edit": "编辑文件"
    case "Read", "read": "读取文件"
    case "Write": "写入文件"
    case "tool", "tool result": "工具活动"
    default: tool.name
    }
  }
  private var details: String {
    var lines = [tool.target ?? tool.name]
    if let changes = tool.changes { lines.append("工具报告 · " + changes) }
    if let code = tool.exitCode { lines.append("退出码 \(code)") }
    if let output = tool.output { lines.append(output) }
    if tool.truncated { lines.append("预览已截断") }
    return lines.joined(separator: "\n")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Button { override = !expanded } label: {
        HStack(spacing: 8) {
          Image(systemName: status.1).foregroundStyle(status.2)
          Text(name).font(Typo.uiMedium).lineLimit(1)
          if let target = tool.target {
            Text(target).font(Typo.monoSmall).foregroundStyle(Palette.text2)
              .lineLimit(1).truncationMode(.middle)
          }
          Spacer(minLength: 4)
          if tool.state == .failed, let code = tool.exitCode {
            Text("退出码 \(code)").foregroundStyle(Palette.danger)
          }
          if let duration = tool.duration {
            Text(TurnMetrics.duration(duration)).monospacedDigit().foregroundStyle(Palette.text3)
          }
          Text(status.0).foregroundStyle(status.2)
          Image(systemName: expanded ? "chevron.up" : "chevron.down").foregroundStyle(Palette.text3)
        }
        .font(Typo.caption)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("tool-card-\(tool.id)")
      .accessibilityValue(expanded ? "已展开" : "已收起")
      if expanded {
        Divider()
        HStack(alignment: .top) {
          Text(details).font(Typo.monoSmall).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
          Button { copyToPasteboard(details) } label: { Image(systemName: "doc.on.doc") }
            .buttonStyle(IconButtonStyle(size: 22)).help("复制工具摘要").accessibilityLabel("复制工具摘要")
        }
      }
    }
    .padding(.horizontal, 12).padding(.vertical, 9)
    .background(Palette.sunken, in: RoundedRectangle(cornerRadius: 8))
    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.line))
    .onChange(of: expandAll) { override = nil }
  }
}

/// Toggle for the tools the agent used in a turn; the list expands inline below.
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
