import LoomCore
import SwiftUI

/// Common header bar at the top of each page: title, optional subtitle and actions.

/// Top bar shared by every page. Leaves room for the traffic lights when the sidebar is hidden.
struct PageHeader<Subtitle: View, Actions: View>: View {
  @ObservedObject var workspace: Workspace
  let title: String
  /// Shown before the title on pages opened from another one.
  var back: (() -> Void)? = nil
  @ViewBuilder var subtitle: () -> Subtitle
  @ViewBuilder var actions: () -> Actions
  var body: some View {
    HStack(spacing: 12) {
      if !workspace.sidebarVisible {
        Button {
          withAnimation(.snappy(duration: 0.25)) { workspace.sidebarVisible = true }
        } label: {
          Image(systemName: "sidebar.left")
        }
        .buttonStyle(.icon)
        .help("显示侧栏（⌃⌘S）")
        .accessibilityLabel("显示侧栏")
        .padding(.leading, 70)
      }
      if let back {
        Button(action: back) { Image(systemName: "chevron.left") }
          .buttonStyle(.icon).help("返回").accessibilityLabel("返回").accessibilityIdentifier("page-back")
      }
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(Typo.heading)
          .lineLimit(1)
          .truncationMode(.tail)
          .textSelection(.enabled)
        subtitle()
      }
      Spacer(minLength: 12)
      actions()
    }
    .padding(.horizontal, 20)
    .frame(height: 60)
    .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
  }
}

extension PageHeader where Subtitle == EmptyView {
  init(
    workspace: Workspace, title: String, @ViewBuilder actions: @escaping () -> Actions
  ) {
    self.init(workspace: workspace, title: title, subtitle: { EmptyView() }, actions: actions)
  }
}
