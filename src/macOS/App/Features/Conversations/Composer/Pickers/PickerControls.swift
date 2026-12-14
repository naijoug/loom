import LoomCore
import SwiftUI

// Pickers in the composer's control row. Each is a chip that opens a panel attached to it;
// the panel lists choices with an explanation and marks the current one.

/// A composer chip that opens an attached panel.
struct ChipPicker<Panel: View>: View {
  let label: ControlLabel
  let id: String
  var help: String? = nil
  @ViewBuilder let panel: (_ close: @escaping () -> Void) -> Panel
  @State private var open = false

  var body: some View {
    Button { open.toggle() } label: { label }
      .buttonStyle(.plain)
      .fixedSize()
      .help(help ?? "")
      .accessibilityIdentifier(id)
      .popover(isPresented: $open, arrowEdge: .top) {
        panel { open = false }
      }
  }
}

/// Panel frame: a small heading, the choices and an optional footnote.
struct PickerPanel<Content: View>: View {
  let title: String
  var footer: String? = nil
  var width: CGFloat = 300
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(title)
        .font(Typo.caption.weight(.semibold))
        .foregroundStyle(Palette.text3)
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 6)
      VStack(spacing: 2) { content }
        .padding(.horizontal, 6)
      if let footer {
        Rectangle().fill(Palette.line).frame(height: 1).padding(.top, 6)
        Text(footer)
          .font(Typo.caption)
          .foregroundStyle(Palette.text3)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 14)
          .padding(.top, 8)
      }
    }
    .padding(.bottom, 10)
    .frame(width: width, alignment: .leading)
  }
}

/// One choice: icon, name, optional explanation and a check when selected.
struct PickerRow<Icon: View>: View {
  let title: String
  var detail: String? = nil
  var mono = false
  let selected: Bool
  var id: String? = nil
  let action: () -> Void
  @ViewBuilder let icon: Icon
  @Environment(\.agentSkin) private var skin

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        icon.frame(width: 22, height: 22)
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(mono ? .system(size: 12.5, design: .monospaced) : Typo.uiMedium)
            .foregroundStyle(Palette.text)
            .lineLimit(1)
            .truncationMode(.middle)
          if let detail {
            Text(detail)
              .font(Typo.caption)
              .foregroundStyle(Palette.text2)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        Spacer(minLength: 6)
        if selected {
          Image(systemName: "checkmark")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(skin.primary)
        }
      }
      .padding(.vertical, 6)
    }
    .buttonStyle(RowButtonStyle(selected: selected))
    .accessibilityIdentifier(id ?? "")
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

/// Rows that scroll past a fixed height. A bare ScrollView collapses inside a popover, so
/// short lists are laid out directly and long ones get an explicit height.
struct PickerList<Content: View>: View {
  let count: Int
  var visible = 8
  @ViewBuilder let content: Content
  var body: some View {
    if count <= visible {
      VStack(spacing: 2) { content }
    } else {
      ScrollView {
        VStack(spacing: 2) { content }
      }
      .frame(height: CGFloat(visible) * 36 + 16)
    }
  }
}

/// Plain symbol in the icon slot of a row.
struct PickerSymbol: View {
  let name: String
  var tint: Color = Palette.text2
  var body: some View {
    Image(systemName: name)
      .font(.system(size: 12, weight: .semibold))
      .foregroundStyle(tint)
      .frame(width: 22, height: 22)
      .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
  }
}

// MARK: - Project

/// Compact control label used by composer menus.
struct ControlLabel: View {
  let text: String
  let symbol: String
  var tint: Color? = nil
  var agent: Agent? = nil
  var chevron = true
  var body: some View {
    HStack(spacing: 5) {
      if let agent {
        AgentBadge(agent: agent, size: 14)
      } else {
        Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold))
          .foregroundStyle(tint ?? Palette.text2)
      }
      Text(text).lineLimit(1).truncationMode(.middle).frame(maxWidth: 180)
      if chevron {
        Image(systemName: "chevron.down").font(.system(size: 7.5, weight: .bold))
          .foregroundStyle(Palette.text3)
      }
    }
    .font(Typo.caption.weight(.medium))
    .foregroundStyle(Palette.text)
    .padding(.horizontal, 8)
    .frame(height: 24)
    .background(
      (tint ?? Palette.text2).opacity(tint == nil ? 0.08 : 0.12), in: RoundedRectangle(cornerRadius: 6))
    .accessibilityElement(children: .combine)
  }
}
