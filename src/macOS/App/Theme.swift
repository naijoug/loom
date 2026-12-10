import AppKit
import LoomCore
import SwiftUI

// MARK: - Tokens

/// Loom's own light/dark palette. Views use these instead of system accent and materials
/// so every page shares one look.
enum Palette {
  static let canvas = dynamic(0xFBFBF9, 0x17181B)
  static let sidebar = dynamic(0xF1F0EC, 0x101114)
  static let surface = dynamic(0xFFFFFF, 0x1F2025)
  static let elevated = dynamic(0xFFFFFF, 0x26272D)
  static let sunken = dynamic(0xF3F2EF, 0x131417)
  static let selected = dynamic(0xFFFFFF, 0x2A2B32)
  static let line = dynamic(0x000000, 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.08)
  static let lineStrong = dynamic(0x000000, 0xFFFFFF, lightAlpha: 0.14, darkAlpha: 0.14)
  static let hover = dynamic(0x000000, 0xFFFFFF, lightAlpha: 0.045, darkAlpha: 0.05)
  static let text = dynamic(0x1C1C1F, 0xECECEF)
  static let text2 = dynamic(0x66666D, 0xA3A3AB)
  static let text3 = dynamic(0x9B9BA2, 0x6C6C75)
  static let accent = dynamic(0x5B5BD6, 0x8B8BF5)
  static let accentSoft = dynamic(0x5B5BD6, 0x8B8BF5, lightAlpha: 0.11, darkAlpha: 0.18)
  static let success = dynamic(0x2F9E62, 0x4CC38A)
  static let warning = dynamic(0xC97A22, 0xF0A04B)
  static let danger = dynamic(0xD14343, 0xF06A6A)
  static let userBubble = dynamic(0xEEEEF9, 0x2A2A45)

  static func dynamic(
    _ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1
  ) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let value = isDark ? dark : light
        return NSColor(
          srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
          blue: CGFloat(value & 0xFF) / 255, alpha: isDark ? darkAlpha : lightAlpha)
      })
  }
}

enum Typo {
  static let title = Font.system(size: 19, weight: .semibold)
  static let heading = Font.system(size: 15, weight: .semibold)
  static let section = Font.system(size: 12, weight: .semibold)
  static let body = Font.system(size: 14)
  static let ui = Font.system(size: 13)
  static let uiMedium = Font.system(size: 13, weight: .medium)
  static let caption = Font.system(size: 11.5)
  static let mono = Font.system(size: 12.5, design: .monospaced)
  static let monoSmall = Font.system(size: 11.5, design: .monospaced)
}

enum Theme {
  static let readingWidth: CGFloat = 720
  static let reportWidth: CGFloat = 680
  static let corner: CGFloat = 8
  static let cardCorner: CGFloat = 12
  static let inputCorner: CGFloat = 14
  static let control: CGFloat = 28
}

// MARK: - Domain styling

extension Kind {
  var title: String { self == .chat ? "Chat" : "Research" }
  var symbol: String { self == .chat ? "bubble.left.and.bubble.right" : "doc.text.magnifyingglass" }
  var newTitle: String { self == .chat ? "新对话" : "新研究" }
}

// MARK: - Buttons

/// One button family for the whole app: same height, radius and type in every page.
struct LoomButtonStyle: ButtonStyle {
  enum Kind { case primary, secondary, ghost, danger }
  var kind: Kind = .secondary
  var small = false
  func makeBody(configuration: Configuration) -> some View {
    Styled(configuration: configuration, kind: kind, small: small)
  }
  private struct Styled: View {
    let configuration: Configuration
    let kind: Kind
    let small: Bool
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false
    var body: some View {
      configuration.label
        .font(small ? Typo.caption.weight(.medium) : Typo.uiMedium)
        .lineLimit(1)
        .foregroundStyle(foreground)
        .padding(.horizontal, small ? 9 : 12)
        .frame(height: small ? 24 : Theme.control)
        .background(background, in: RoundedRectangle(cornerRadius: small ? 6 : 7))
        .overlay {
          if kind == .secondary {
            RoundedRectangle(cornerRadius: small ? 6 : 7).strokeBorder(Palette.lineStrong, lineWidth: 1)
          }
        }
        .opacity(enabled ? 1 : 0.45)
        .contentShape(RoundedRectangle(cornerRadius: 7))
        .onHover { hovering = $0 && enabled }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
    private var foreground: Color {
      switch kind {
      case .primary: .white
      case .secondary: Palette.text
      case .ghost: hovering ? Palette.text : Palette.text2
      case .danger: Palette.danger
      }
    }
    private var background: Color {
      let pressed = configuration.isPressed
      switch kind {
      case .primary: return Palette.accent.opacity(pressed ? 0.8 : hovering ? 0.9 : 1)
      case .secondary: return pressed ? Palette.hover : hovering ? Palette.hover : Palette.surface
      case .ghost: return pressed || hovering ? Palette.hover : .clear
      case .danger: return Palette.danger.opacity(pressed ? 0.18 : hovering ? 0.12 : 0.07)
      }
    }
  }
}

extension ButtonStyle where Self == LoomButtonStyle {
  static func loom(_ kind: LoomButtonStyle.Kind = .secondary, small: Bool = false) -> LoomButtonStyle {
    LoomButtonStyle(kind: kind, small: small)
  }
}

/// Square icon-only button with a hover fill.
struct IconButtonStyle: ButtonStyle {
  var size: CGFloat = 26
  func makeBody(configuration: Configuration) -> some View {
    Styled(configuration: configuration, size: size)
  }
  private struct Styled: View {
    let configuration: Configuration
    let size: CGFloat
    @State private var hovering = false
    var body: some View {
      configuration.label
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(hovering ? Palette.text : Palette.text2)
        .frame(width: size, height: size)
        .background(
          configuration.isPressed || hovering ? Palette.hover : .clear,
          in: RoundedRectangle(cornerRadius: 6)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
  }
}

extension ButtonStyle where Self == IconButtonStyle {
  static var icon: IconButtonStyle { IconButtonStyle() }
}

/// Sidebar and list rows: full-width target, solid selected block, light hover.
struct RowButtonStyle: ButtonStyle {
  var selected = false
  func makeBody(configuration: Configuration) -> some View {
    Styled(configuration: configuration, selected: selected)
  }
  private struct Styled: View {
    let configuration: Configuration
    let selected: Bool
    @State private var hovering = false
    var body: some View {
      configuration.label
        .font(Typo.ui)
        .foregroundStyle(selected ? Palette.text : Palette.text.opacity(0.88))
        .padding(.horizontal, 10)
        .frame(minHeight: 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
          RoundedRectangle(cornerRadius: 7)
            .fill(selected ? Palette.selected : (configuration.isPressed || hovering) ? Palette.hover : .clear)
            .shadow(color: .black.opacity(selected ? 0.06 : 0), radius: 1, y: 1)
        }
        .overlay {
          if selected { RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.line, lineWidth: 1) }
        }
        .contentShape(RoundedRectangle(cornerRadius: 7))
        .onHover { hovering = $0 }
    }
  }
}

// MARK: - Small components

/// Round agent mark used in the sidebar, transcript, settings and terminals.
/// Small label for metadata such as agent, project and model.
struct MetaChip: View {
  let text: String
  var symbol: String? = nil
  var tint: Color? = nil
  var body: some View {
    HStack(spacing: 4) {
      if let symbol { Image(systemName: symbol).font(.system(size: 9.5, weight: .semibold)) }
      Text(text).lineLimit(1).truncationMode(.middle)
    }
    .font(Typo.caption)
    .foregroundStyle(tint ?? Palette.text2)
    .padding(.horizontal, 7)
    .frame(height: 20)
    .background((tint ?? Palette.text2).opacity(0.1), in: RoundedRectangle(cornerRadius: 5))
  }
}

/// Turn status shown under each answer. Completed turns stay quiet.
struct TurnStatusBadge: View {
  let status: String
  var body: some View {
    HStack(spacing: 5) {
      if status == "running" {
        RunningDots(tint: color, size: 3.5)
      } else {
        Circle().fill(color).frame(width: 6, height: 6)
      }
      Text(label)
    }
    .font(Typo.caption.weight(.medium))
    .foregroundStyle(color)
    .padding(.horizontal, 8)
    .frame(height: 20)
    .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 5))
  }
  private var label: String {
    [
      "running": "运行中", "completed": "已完成", "failed": "失败", "cancelled": "已停止",
      "timeout": "已超时", "interrupted": "已中断",
    ][status] ?? status
  }
  private var color: Color {
    switch status {
    case "running": Palette.accent
    case "completed": Palette.success
    case "cancelled": Palette.text2
    case "interrupted", "timeout": Palette.warning
    default: Palette.danger
    }
  }
}

/// Inline notice for availability, environment warnings, source changes and errors.
struct NoticeBanner<Actions: View>: View {
  let text: String
  var symbol = "exclamationmark.triangle.fill"
  var tint: Color = Palette.warning
  @ViewBuilder var actions: () -> Actions
  var body: some View {
    HStack(alignment: .center, spacing: 10) {
      Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
      Text(text).font(Typo.ui).foregroundStyle(Palette.text).layoutPriority(1).textSelection(.enabled)
      Spacer(minLength: 8)
      actions()
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.corner))
    .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(tint.opacity(0.22), lineWidth: 1))
  }
}

extension NoticeBanner where Actions == EmptyView {
  init(text: String, symbol: String = "exclamationmark.triangle.fill", tint: Color = Palette.warning) {
    self.init(text: text, symbol: symbol, tint: tint) { EmptyView() }
  }
}

/// Plain text field with a search glyph and clear button.
struct SearchField: View {
  @Binding var text: String
  var prompt = "搜索"
  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold))
        .foregroundStyle(Palette.text3)
      TextField(prompt, text: $text).textFieldStyle(.plain).font(Typo.ui)
      if !text.isEmpty {
        Button {
          text = ""
        } label: {
          Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.text3)
        }.buttonStyle(.plain).accessibilityLabel("清除搜索")
      }
    }
    .padding(.horizontal, 9)
    .frame(height: 28)
    .background(Palette.hover, in: RoundedRectangle(cornerRadius: 7))
  }
}

/// Section label used above groups of rows or fields.
struct SectionLabel: View {
  let text: String
  var body: some View {
    Text(text).font(Typo.section).foregroundStyle(Palette.text3).textCase(nil)
  }
}

struct Card: ViewModifier {
  var padding: CGFloat = 0
  func body(content: Content) -> some View {
    content
      .padding(padding)
      .background(Palette.surface, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
      .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.line, lineWidth: 1))
  }
}

extension View {
  func card(padding: CGFloat = 0) -> some View { modifier(Card(padding: padding)) }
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
      if !rows[rows.count - 1].items.isEmpty
        && rows[rows.count - 1].width + spacing + size.width > width
      {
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

/// Text field drawn on the design system's surface, used by every form.
struct LoomFieldStyle: TextFieldStyle {
  var mono = false
  func _body(configuration: TextField<Self._Label>) -> some View {
    configuration
      .textFieldStyle(.plain)
      .font(mono ? Typo.mono : Typo.ui)
      .padding(.horizontal, 10)
      .frame(minHeight: Theme.control + 2)
      .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
      .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Palette.line, lineWidth: 1))
  }
}

extension TextFieldStyle where Self == LoomFieldStyle {
  static var loom: LoomFieldStyle { LoomFieldStyle() }
  static var loomMono: LoomFieldStyle { LoomFieldStyle(mono: true) }
}

/// Small colored status pill: dot plus label.
struct StatusPill: View {
  let text: String
  let tint: Color
  var live = false
  var body: some View {
    HStack(spacing: 5) {
      PulseDot(tint: tint, size: 6, active: live)
      Text(text)
    }
    .font(.system(size: 11, weight: .medium))
    .foregroundStyle(tint)
    .padding(.horizontal, 7)
    .frame(height: 20)
    .background(tint.opacity(0.12), in: Capsule())
  }
}
