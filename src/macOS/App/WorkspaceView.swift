import LoomCore
import SwiftUI

/// Root of the single Loom window: a custom sidebar and one page at a time.
/// The title bar is hidden; the traffic lights sit over the sidebar header.
struct WorkspaceView: View {
  @ObservedObject var workspace: Workspace
  var body: some View {
    HStack(spacing: 0) {
      if workspace.sidebarVisible {
        SidebarView(workspace: workspace)
          .frame(width: 260)
          .transition(.move(edge: .leading))
        Rectangle().fill(Palette.line).frame(width: 1)
      }
      Group {
        switch workspace.page {
        case .conversations:
          if workspace.kind == .research {
            ResearchPage(workspace: workspace)
          } else {
            ChatPage(workspace: workspace)
          }
        case .terminals: TerminalPage(workspace: workspace)
        case .settings: SettingsPage(workspace: workspace)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Palette.canvas)
      .overlay(alignment: .top) { ErrorToast(workspace: workspace) }
    }
    .ignoresSafeArea(.container, edges: .top)
    .tint(Palette.accent)
    .foregroundStyle(Palette.text)
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in workspace.hydrateEnvironment() }
  }
}

/// Top bar shared by every page. Leaves room for the traffic lights when the sidebar is hidden.
struct PageHeader<Subtitle: View, Actions: View>: View {
  @ObservedObject var workspace: Workspace
  let title: String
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
        .padding(.leading, 70)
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

/// Sidebar: Chat / Research switch, search, project-grouped history, and app pages.
struct SidebarView: View {
  @ObservedObject var workspace: Workspace
  @State private var query = ""
  @State private var collapsed = Set<String>()
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 2) {
        Spacer()
        Button {
          withAnimation(.snappy(duration: 0.25)) { workspace.sidebarVisible = false }
        } label: {
          Image(systemName: "sidebar.left")
        }
        .buttonStyle(.icon)
        .help("隐藏侧栏（⌃⌘S）")
        Button {
          workspace.newConversation()
        } label: {
          Image(systemName: "square.and.pencil")
        }
        .buttonStyle(.icon)
        .help("新对话（⌘N）")
        .accessibilityLabel("新对话")
      }
      .padding(.horizontal, 10)
      .frame(height: 52)
      kindSwitch.padding(.horizontal, 12)
      SearchField(text: $query, prompt: workspace.kind == .chat ? "搜索对话" : "搜索研究")
        .padding(.horizontal, 12)
        .padding(.top, 10)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 1) { history }
          .padding(.horizontal, 8)
          .padding(.vertical, 8)
      }
      .scrollIndicators(.never)
      Rectangle().fill(Palette.line).frame(height: 1)
      VStack(spacing: 2) {
        pageRow("终端", symbol: "terminal", id: "open-terminals", page: .terminals)
        pageRow(
          "Agent 设置", symbol: "slider.horizontal.3", id: "agent-settings", page: .settings,
          trailing: workspace.availableAgents.isEmpty
            ? "未启用" : "\(workspace.availableAgents.count) 个可用")
      }
      .padding(8)
    }
    .background(Palette.sidebar)
  }

  private var kindSwitch: some View {
    HStack(spacing: 2) {
      ForEach(Kind.allCases, id: \.self) { kind in
        let active = workspace.kind == kind
        let current = active && workspace.page == .conversations
        Button {
          workspace.change(kind)
        } label: {
          HStack(spacing: 6) {
            Image(systemName: kind.symbol).font(.system(size: 11, weight: .semibold))
            Text(kind.title)
          }
          .font(Typo.uiMedium)
          .foregroundStyle(current ? Palette.text : Palette.text2)
          .frame(maxWidth: .infinity)
          .frame(height: 26)
          .background {
            if active {
              RoundedRectangle(cornerRadius: 6)
                .fill(current ? Palette.selected : Palette.hover)
                .shadow(color: .black.opacity(current ? 0.08 : 0), radius: 1.5, y: 1)
            }
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("section-" + kind.rawValue)
      }
    }
    .padding(2)
    .background(Palette.hover, in: RoundedRectangle(cornerRadius: 8))
    .animation(.snappy(duration: 0.18), value: workspace.kind)
  }

  @ViewBuilder private var history: some View {
    // Conversations that need the user come first; within a state, latest activity first.
    let states = workspace.statuses
    let items = workspace.items.enumerated().filter {
      query.isEmpty || $0.element.title.localizedCaseInsensitiveContains(query)
    }
    .sorted {
      let a = states[$0.element.id], b = states[$1.element.id]
      return (a?.attention ?? .idle, -(a?.activity ?? 0), $0.offset)
        < (b?.attention ?? .idle, -(b?.activity ?? 0), $1.offset)
    }
    .map(\.element)
    let groups =
      workspace.projects.map { p in (key: p.id, name: p.name, items: items.filter { $0.project == p.id }) }
      + [(key: "-", name: "无项目", items: items.filter { $0.project == nil })]
    if items.isEmpty {
      VStack(spacing: 6) {
        Image(systemName: query.isEmpty ? "tray" : "magnifyingglass")
          .font(.system(size: 18))
          .foregroundStyle(Palette.text3)
        Text(query.isEmpty ? (workspace.kind == .chat ? "还没有对话" : "还没有研究") : "没有匹配的记录")
          .font(Typo.caption)
          .foregroundStyle(Palette.text3)
      }
      .frame(maxWidth: .infinity)
      .padding(.top, 36)
    }
    ForEach(groups.filter { !$0.items.isEmpty }, id: \.key) { group in
      let open = !collapsed.contains(group.key) || !query.isEmpty
      Button {
        withAnimation(.snappy(duration: 0.2)) {
          if collapsed.contains(group.key) { collapsed.remove(group.key) } else { collapsed.insert(group.key) }
        }
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "chevron.right")
            .font(.system(size: 8.5, weight: .bold))
            .rotationEffect(.degrees(open ? 90 : 0))
            .frame(width: 10)
          Text(group.name).lineLimit(1).truncationMode(.middle)
          Spacer(minLength: 4)
          Text("\(group.items.count)").monospacedDigit()
        }
        .font(Typo.section)
        .foregroundStyle(Palette.text3)
        .padding(.horizontal, 8)
        .frame(height: 26)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .padding(.top, 6)
      .help(group.name)
      if open {
        ForEach(group.items) { item in
          Button {
            workspace.select(item.id)
          } label: {
            HStack(spacing: 8) {
              AgentBadge(agent: item.agent, size: 14)
              Text(item.title.isEmpty ? "未命名" : item.title)
                .lineLimit(1)
                .truncationMode(.tail)
              Spacer(minLength: 0)
              let state = workspace.statuses[item.id]?.attention
                ?? (workspace.active.contains(item.id) ? .running : .idle)
              AttentionIndicator(attention: state, tint: item.agent.tint)
                .accessibilityIdentifier("sidebar-status-" + item.id)
            }
          }
          .buttonStyle(RowButtonStyle(selected: item.id == workspace.selected && workspace.page == .conversations))
          .help(item.title)
          .accessibilityIdentifier("conversation-" + item.id)
        }
      }
    }
  }

  private func pageRow(
    _ title: String, symbol: String, id: String, page: Page, trailing: String? = nil
  ) -> some View {
    let selected = workspace.page == page
    return Button {
      workspace.page = page
    } label: {
      HStack(spacing: 9) {
        Image(systemName: symbol)
          .font(.system(size: 12, weight: .medium))
          .frame(width: 16)
          .foregroundStyle(selected ? Palette.accent : Palette.text2)
        Text(title)
        Spacer(minLength: 0)
        if let trailing { Text(trailing).font(Typo.caption).foregroundStyle(Palette.text3) }
      }
    }
    .buttonStyle(RowButtonStyle(selected: selected))
    .accessibilityIdentifier(id)
  }
}

extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }
