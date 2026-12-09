import LoomCore
import SwiftUI

/// Root of the single Loom window: navigation sidebar plus one page at a time.
struct WorkspaceView: View {
  @ObservedObject var workspace: Workspace
  @State private var query = ""
  var body: some View {
    NavigationSplitView {
      SidebarView(workspace: workspace, query: query)
        .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 340)
    } detail: {
      Group {
        switch workspace.page {
        case .conversations: ConversationPage(workspace: workspace)
        case .terminals: TerminalPage(workspace: workspace)
        case .settings: SettingsPage(workspace: workspace)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color(nsColor: .windowBackgroundColor))
      .overlay(alignment: .top) { ErrorToast(workspace: workspace) }
    }
    .navigationTitle(pageTitle)
    .searchable(text: $query, placement: .sidebar, prompt: "搜索对话")
    .toolbar {
      if workspace.page == .conversations {
        ToolbarItem(placement: .primaryAction) {
          Button {
            workspace.select(nil)
          } label: {
            Label("新对话", systemImage: "square.and.pencil")
          }.help("新对话（⌘N）")
        }
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in workspace.hydrateEnvironment() }
  }
  private var pageTitle: String {
    switch workspace.page {
    case .conversations: workspace.kind.title
    case .terminals: "终端"
    case .settings: "Agent 设置"
    }
  }
}

/// Errors slide in at the top of the page instead of interrupting with an alert.
private struct ErrorToast: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    ZStack {
      if let error = workspace.error {
        HStack(alignment: .top, spacing: 10) {
          Image(systemName: "exclamationmark.octagon.fill").foregroundStyle(.red)
          Text(error).font(.callout).lineLimit(6).textSelection(.enabled)
            .layoutPriority(1)
          Spacer(minLength: 4)
          Button {
            workspace.error = nil
          } label: {
            Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary)
          }.buttonStyle(.plain).accessibilityLabel("关闭提示").accessibilityIdentifier("error-dismiss")
        }
        .padding(12)
        .frame(maxWidth: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.red.opacity(0.3), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        .padding(.top, 10)
        .padding(.horizontal, 20)
        .transition(.move(edge: .top).combined(with: .opacity))
      }
    }
    .animation(.snappy, value: workspace.error)
  }
}

/// Sidebar navigation: pages on top, conversation history grouped by project below.
struct SidebarView: View {
  @ObservedObject var workspace: Workspace
  let query: String
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 2) {
        navRow(
          "Chat", symbol: Kind.chat.symbol, id: "section-chat",
          selected: workspace.page == .conversations && workspace.kind == .chat
        ) { workspace.change(.chat) }
        navRow(
          "Research", symbol: Kind.research.symbol, id: "section-research",
          selected: workspace.page == .conversations && workspace.kind == .research
        ) { workspace.change(.research) }
        navRow(
          "终端", symbol: "terminal", id: "open-terminals",
          selected: workspace.page == .terminals
        ) { workspace.page = .terminals }
        if workspace.page == .conversations { history }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      VStack(spacing: 0) {
        Divider()
        navRow(
          "Agent 设置", symbol: "gearshape", id: "agent-settings",
          selected: workspace.page == .settings,
          trailing: agentSummary
        ) { workspace.page = .settings }
        .padding(10)
      }
    }
  }

  private var agentSummary: String {
    let count = workspace.availableAgents.count
    return count == 0 ? "未启用" : "\(count) 个可用"
  }

  @ViewBuilder private var history: some View {
    let items = workspace.items.filter {
      query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)
    }
    let groups =
      workspace.projects.map { project in
        (name: project.name, items: items.filter { $0.project == project.id })
      } + [(name: "无项目", items: items.filter { $0.project == nil })]
    Text(workspace.kind == .chat ? "对话" : "研究")
      .font(.caption.weight(.semibold))
      .foregroundStyle(.secondary)
      .padding(.horizontal, 8)
      .padding(.top, 18)
      .padding(.bottom, 2)
    if items.isEmpty {
      Text(query.isEmpty ? "还没有记录" : "没有匹配的记录")
        .font(.callout)
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }
    ForEach(groups.filter { !$0.items.isEmpty }, id: \.name) { group in
      Label(group.name, systemImage: "folder")
        .font(.caption)
        .foregroundStyle(.secondary)
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, 8)
        .padding(.top, 10)
        .padding(.bottom, 2)
      ForEach(group.items) { item in
        Button {
          workspace.select(item.id)
        } label: {
          HStack(spacing: 8) {
            AgentAvatar(agent: item.agent, size: 18)
            Text(item.title.isEmpty ? "未命名" : item.title)
              .lineLimit(1)
              .truncationMode(.tail)
            Spacer(minLength: 0)
            if workspace.active.contains(item.id) { ProgressView().controlSize(.mini) }
          }
        }
        .buttonStyle(RowButtonStyle(selected: item.id == workspace.selected))
        .help(item.title)
        .accessibilityIdentifier("conversation-" + item.id)
      }
    }
  }

  private func navRow(
    _ title: String, symbol: String, id: String, selected: Bool, trailing: String? = nil,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 9) {
        Image(systemName: symbol)
          .frame(width: 18)
          .foregroundStyle(selected ? Color.accentColor : .secondary)
        Text(title).fontWeight(selected ? .semibold : .regular)
        Spacer(minLength: 0)
        if let trailing {
          Text(trailing).font(.caption).foregroundStyle(.secondary)
        }
      }
    }
    .buttonStyle(RowButtonStyle(selected: selected))
    .accessibilityIdentifier(id)
  }
}

extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }
