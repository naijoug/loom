import LoomCore
import SwiftUI

/// Root of the single Loom window: a custom sidebar and one page at a time.
/// The title bar is hidden; the traffic lights sit over the sidebar header.
struct WorkspaceView: View {
  @ObservedObject var workspace: Workspace
  @AppStorage(WindowLayout.sidebarKey) private var sidebarWidth = Double(WindowLayout.defaultSidebar)
  var body: some View {
    HStack(spacing: 0) {
      if workspace.sidebarVisible {
        SidebarView(workspace: workspace)
          .frame(width: sidebarWidth)
          .transition(.move(edge: .leading))
        SidebarHandle(width: $sidebarWidth)
      }
      Group {
        switch workspace.page {
        case .conversations:
          if workspace.kind == .research {
            ResearchPage(workspace: workspace)
          } else {
            ChatPage(workspace: workspace)
          }
        case .plan: PlanPage(workspace: workspace, model: workspace.plan)
        case .library: LibraryPage(workspace: workspace, model: workspace.library)
        case .terminals: TerminalPage(workspace: workspace)
        case .settings: SettingsPage(workspace: workspace)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Palette.canvas)
      .overlay(alignment: .top) { ErrorToast(workspace: workspace) }
    }
    .ignoresSafeArea(.container, edges: .top)
    .modifier(ConversationDialogs(workspace: workspace))
    .sheet(item: $workspace.worktreeDialog) { dialog in
      switch dialog {
      case .create(let project, let starts):
        NewWorktreeSheet(workspace: workspace, project: project, starts: starts)
      case .manage(let project): WorktreeManager(workspace: workspace, project: project)
      }
    }
    .background(WindowSizer())
    .tint(Palette.accent)
    .foregroundStyle(Palette.text)
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in workspace.hydrateEnvironment() }
  }
}

/// Errors slide in at the top of the page instead of interrupting with an alert.
private struct ErrorToast: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    ZStack {
      if let error = workspace.error {
        HStack(alignment: .top, spacing: 10) {
          Image(systemName: "exclamationmark.octagon.fill").foregroundStyle(Palette.danger)
          Text(error).font(Typo.ui).lineLimit(6).textSelection(.enabled).layoutPriority(1)
          Spacer(minLength: 4)
          Button {
            workspace.error = nil
          } label: {
            Image(systemName: "xmark")
          }
          .buttonStyle(IconButtonStyle(size: 20))
          .accessibilityLabel("关闭提示")
          .accessibilityIdentifier("error-dismiss")
        }
        .padding(12)
        .frame(maxWidth: 560)
        .background(Palette.elevated, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.danger.opacity(0.3), lineWidth: 1))
        .shadow(color: .black.opacity(0.16), radius: 16, y: 6)
        .padding(.top, 68)
        .padding(.horizontal, 20)
        .transition(.move(edge: .top).combined(with: .opacity))
      }
    }
    .animation(.snappy, value: workspace.error)
  }
}
