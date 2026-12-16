import LoomCore
import SwiftUI

/// Left sidebar. One navigation list (Chat, Research, Bot, Terminal) with the conversation
/// history below and Settings at the bottom. While Settings is open, the sidebar becomes the
/// Settings navigation, so the window never shows two lists side by side.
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
          if workspace.page == .settings || workspace.page == .terminals { workspace.change(.chat) }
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
      if workspace.page == .settings { settingsNavigation } else { mainNavigation }
    }
    .background(Palette.sidebar)
  }

  // MARK: Main

  private var isBot: Bool { workspace.bot(for: workspace.selected) != nil }

  @ViewBuilder private var mainNavigation: some View {
    VStack(spacing: 1) {
      navRow(
        Kind.chat.title, symbol: "bubble.left.and.text.bubble.right", id: "section-chat",
        selected: workspace.page == .conversations && workspace.kind == .chat && !isBot
      ) { workspace.change(.chat) }
      navRow(
        Kind.research.title, symbol: "doc.text.magnifyingglass", id: "section-research",
        selected: workspace.page == .conversations && workspace.kind == .research
      ) { workspace.change(.research) }
      if workspace.botSupported {
        let bot = workspace.bots.first
        let state = bot?.conversation.flatMap { workspace.statuses[$0]?.attention } ?? .idle
        navRow(
          "Bot", symbol: "sparkles", id: "open-bot",
          selected: workspace.page == .conversations && isBot, detail: bot?.name, state: state
        ) { workspace.openBot(bot?.id ?? Bot.defaultID) }
      }
      navRow("终端", symbol: "terminal", id: "open-terminals", selected: workspace.page == .terminals) {
        workspace.page = .terminals
      }
    }
    .padding(.horizontal, 8)
    HStack {
      Text("最近").font(Typo.section).foregroundStyle(Palette.text3)
      Spacer()
    }
    .padding(.horizontal, 16)
    .padding(.top, 16)
    SearchField(text: $query, prompt: workspace.kind == .chat ? "搜索对话" : "搜索研究")
      .padding(.horizontal, 12)
      .padding(.top, 6)
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 1) { history }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }
    .scrollIndicators(.never)
    Rectangle().fill(Palette.line).frame(height: 1)
    navRow(
      "设置", symbol: "gearshape", id: "agent-settings", selected: false,
      detail: workspace.availableAgents.isEmpty ? "未启用 Agent" : "\(workspace.availableAgents.count) 个 Agent"
    ) { workspace.page = .settings }
    .padding(8)
  }

  // MARK: Settings

  @ViewBuilder private var settingsNavigation: some View {
    VStack(alignment: .leading, spacing: 1) {
      navRow("返回", symbol: "chevron.left", id: "settings-back", selected: false) {
        workspace.page = .conversations
      }
      Text("设置")
        .font(Typo.section)
        .foregroundStyle(Palette.text3)
        .padding(.horizontal, 8)
        .padding(.top, 14)
        .padding(.bottom, 4)
      ForEach(SettingsTab.allCases, id: \.self) { tab in
        if tab != .bot || workspace.botSupported {
          navRow(
            tab.title, symbol: tab.symbol, id: "settings-tab-" + tab.rawValue,
            selected: workspace.settingsTab == tab
          ) { workspace.settingsTab = tab }
        }
      }
      Spacer()
    }
    .padding(.horizontal, 8)
  }

  /// One sidebar row: icon, title, optional detail and status. Every navigation row uses it.
  private func navRow(
    _ title: String, symbol: String, id: String, selected: Bool, detail: String? = nil,
    state: Attention = .idle, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 9) {
        Image(systemName: symbol)
          .font(.system(size: 12, weight: .medium))
          .frame(width: 16)
          .foregroundStyle(selected ? Palette.accent : Palette.text2)
        Text(title)
        Spacer(minLength: 0)
        if let detail { Text(detail).font(Typo.caption).foregroundStyle(Palette.text3).lineLimit(1) }
        if state != .idle { AttentionIndicator(attention: state, tint: Palette.accent) }
      }
    }
    .buttonStyle(RowButtonStyle(selected: selected))
    .accessibilityIdentifier(id)
  }

  @ViewBuilder private var history: some View {
    // Conversations that need the user come first; within a state, latest activity first.
    let states = workspace.statuses
    // Bot conversations (in bot workspaces) open from the Bot row, not the conversation list.
    let botPaths = workspace.botProjectPaths
    let botProjects = Set(workspace.projects.filter { botPaths.contains($0.path) }.map(\.id))
    let items = workspace.items.enumerated().filter {
      !botProjects.contains($0.element.project ?? "")
        && (query.isEmpty || $0.element.title.localizedCaseInsensitiveContains(query))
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
              AttentionIndicator(attention: state, tint: Palette.accent)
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
}
