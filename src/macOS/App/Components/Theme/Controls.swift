import AppKit
import LoomCore
import SwiftUI

/// Small reusable controls: chips, banners, search field, section labels, cards and pills.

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
      // The text wraps; the actions keep their labels.
      HStack(spacing: 10) { actions() }.fixedSize()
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

extension View {
  /// Opaque popover background. The negative padding also covers the popover's arrow, which
  /// otherwise keeps the translucent system material.
  func popoverSurface() -> some View { background(Palette.elevated.padding(-80)) }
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
