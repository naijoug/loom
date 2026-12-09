import LoomCore
import SwiftUI

/// Shared metrics and small building blocks so every Loom window reads as one system.
enum Theme {
  static let readingWidth: CGFloat = 780
  static let corner: CGFloat = 10
  static let cardCorner: CGFloat = 14
  static let hairline = Color.primary.opacity(0.08)
  static let fill = Color.primary.opacity(0.045)
  static let strongFill = Color.primary.opacity(0.08)
}

extension Kind {
  var title: String { self == .chat ? "Chat" : "Research" }
  var symbol: String { self == .chat ? "bubble.left.and.bubble.right" : "books.vertical" }
  var newTitle: String { self == .chat ? "新对话" : "新研究" }
}

extension Agent {
  var symbol: String {
    switch self {
    case .codex: "chevron.left.forwardslash.chevron.right"
    case .claude: "sparkle"
    case .opencode: "curlybraces"
    case .acp: "point.3.connected.trianglepath.dotted"
    }
  }
  var tint: Color {
    switch self {
    case .codex: .teal
    case .claude: .orange
    case .opencode: .indigo
    case .acp: .purple
    }
  }
}

/// Round agent mark used in the sidebar, transcript, settings and terminals.
struct AgentAvatar: View {
  let agent: Agent
  var size: CGFloat = 22
  var body: some View {
    Image(systemName: agent.symbol)
      .font(.system(size: size * 0.48, weight: .semibold))
      .foregroundStyle(agent.tint)
      .frame(width: size, height: size)
      .background(agent.tint.opacity(0.15), in: Circle())
      .accessibilityHidden(true)
  }
}

/// Small rounded label for metadata such as agent, project and model.
struct MetaChip: View {
  let text: String
  var symbol: String? = nil
  var body: some View {
    HStack(spacing: 4) {
      if let symbol { Image(systemName: symbol).imageScale(.small) }
      Text(text).lineLimit(1)
    }
    .font(.caption)
    .foregroundStyle(.secondary)
    .padding(.horizontal, 7)
    .padding(.vertical, 3)
    .background(Theme.fill, in: Capsule())
  }
}

/// Turn status shown under each answer. Completed turns stay quiet.
struct TurnStatusBadge: View {
  let status: String
  var body: some View {
    HStack(spacing: 5) {
      if status == "running" {
        ProgressView().controlSize(.mini)
      } else {
        Image(systemName: symbol)
      }
      Text(label)
    }
    .font(.caption.weight(.medium))
    .foregroundStyle(color)
    .padding(.horizontal, 8)
    .padding(.vertical, 3)
    .background(color.opacity(0.12), in: Capsule())
  }
  private var label: String {
    [
      "running": "运行中", "completed": "已完成", "failed": "失败", "cancelled": "已停止",
      "timeout": "已超时", "interrupted": "已中断",
    ][status] ?? status
  }
  private var symbol: String {
    switch status {
    case "completed": "checkmark.circle.fill"
    case "cancelled": "stop.circle.fill"
    case "timeout": "clock.badge.exclamationmark"
    case "interrupted": "bolt.horizontal.circle.fill"
    default: "exclamationmark.triangle.fill"
    }
  }
  private var color: Color {
    switch status {
    case "running": .accentColor
    case "completed": .green
    case "cancelled": .secondary
    case "interrupted", "timeout": .orange
    default: .red
    }
  }
}

/// Inline notice used for agent availability, environment warnings and source changes.
struct NoticeBanner<Actions: View>: View {
  let text: String
  var symbol = "exclamationmark.triangle.fill"
  var tint: Color = .orange
  @ViewBuilder var actions: () -> Actions
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: symbol).foregroundStyle(tint)
      Text(text).layoutPriority(1).textSelection(.enabled)
      Spacer(minLength: 8)
      actions()
    }
    .font(.callout)
    .padding(.horizontal, 12)
    .padding(.vertical, 9)
    .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: Theme.corner))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(tint.opacity(0.25), lineWidth: 0.5))
  }
}

extension NoticeBanner where Actions == EmptyView {
  init(text: String, symbol: String = "exclamationmark.triangle.fill", tint: Color = .orange) {
    self.init(text: text, symbol: symbol, tint: tint) { EmptyView() }
  }
}

/// Sidebar and list rows: full-width hit target with hover and selection fills.
struct RowButtonStyle: ButtonStyle {
  var selected = false
  func makeBody(configuration: Configuration) -> some View {
    RowBody(configuration: configuration, selected: selected)
  }
  private struct RowBody: View {
    let configuration: Configuration
    let selected: Bool
    @State private var hovering = false
    var body: some View {
      configuration.label
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
          RoundedRectangle(cornerRadius: 7).fill(
            selected
              ? Color.accentColor.opacity(0.18)
              : (configuration.isPressed
                ? Theme.strongFill : hovering ? Theme.fill : Color.clear))
        )
        .contentShape(RoundedRectangle(cornerRadius: 7))
        .onHover { hovering = $0 }
    }
  }
}

/// Wrapping row layout for reference chips.
struct FlowLayout: Layout {
  var spacing: CGFloat = 6
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
    let width = rows.map(\.width).max() ?? 0
    let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
    return CGSize(width: min(width, proposal.width ?? width), height: height)
  }
  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    var y = bounds.minY
    for row in arrange(width: bounds.width, subviews: subviews) {
      var x = bounds.minX
      for index in row.items {
        let size = subviews[index].sizeThatFits(.unspecified)
        subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
        x += size.width + spacing
      }
      y += row.height + spacing
    }
  }
  private struct Row {
    var items = [Int]()
    var width: CGFloat = 0
    var height: CGFloat = 0
  }
  private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
    var rows = [Row()]
    for (index, view) in subviews.enumerated() {
      let size = view.sizeThatFits(.unspecified)
      if !rows[rows.count - 1].items.isEmpty && rows[rows.count - 1].width + spacing + size.width > width {
        rows.append(Row())
      }
      var row = rows[rows.count - 1]
      row.width += (row.items.isEmpty ? 0 : spacing) + size.width
      row.height = max(row.height, size.height)
      row.items.append(index)
      rows[rows.count - 1] = row
    }
    return rows.filter { !$0.items.isEmpty }
  }
}

/// Copy text to the general pasteboard.
func copyToPasteboard(_ text: String) {
  NSPasteboard.general.clearContents()
  NSPasteboard.general.setString(text, forType: .string)
}
