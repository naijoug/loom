import LoomCore
import SwiftUI

/// Left sidebar. One navigation list (Chat, Research, Bot, Terminal) with the conversation
/// history below and Settings at the bottom. While Settings is open, the sidebar becomes the
/// Settings navigation, so the window never shows two lists side by side.
struct SidebarView: View {
  @ObservedObject var workspace: Workspace
  @State private var query = ""
  @FocusState private var searching: Bool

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
        .accessibilityLabel("隐藏侧栏")
      }
      .padding(.horizontal, 10)
      .frame(height: 52)
      if workspace.page == .settings { settingsNavigation } else { mainNavigation }
    }
    .background(Palette.sidebar)
    .onChange(of: workspace.searchRequest, initial: true) { _, request in
      if request > 0 { searching = true }
    }
  }

  // MARK: Main

  private var isBot: Bool { workspace.bot(for: workspace.selected) != nil }

  @ViewBuilder private var mainNavigation: some View {
    Button { workspace.newConversation() } label: {
      HStack(spacing: 9) {
        Image(systemName: "square.and.pencil").font(.system(size: 12, weight: .medium)).frame(width: 16)
          .foregroundStyle(Palette.accent)
        Text(workspace.kind.newTitle).font(Typo.uiMedium)
        Spacer(minLength: 0)
        Text("⌘N").font(Typo.caption).foregroundStyle(Palette.text3)
      }
      .frame(height: 32)
    }
    .buttonStyle(RowButtonStyle())
    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 7))
    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.line, lineWidth: 1))
    .accessibilityIdentifier("new-conversation")
    .padding(.horizontal, 8)
    .padding(.bottom, 8)
    VStack(spacing: 1) {
      navRow(
        Kind.chat.title, symbol: "bubble.left.and.text.bubble.right", id: "section-chat",
        selected: workspace.page == .conversations && workspace.kind == .chat && !isBot
      ) { workspace.change(.chat) }
      navRow(
        Kind.research.title, symbol: "doc.text.magnifyingglass", id: "section-research",
        selected: workspace.page == .conversations && workspace.kind == .research
      ) { workspace.change(.research) }
      if workspace.tasksSupported {
        navRow(
          "计划", symbol: "checklist", id: "open-plan", selected: workspace.page == .plan, detail: workspace.planDetail
        ) { workspace.page = .plan }
      }
      if workspace.librarySupported {
        navRow(
          "资料库", symbol: "books.vertical", id: "open-library", selected: workspace.page == .library,
          detail: nil
        ) { workspace.page = .library }
      }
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
    SearchField(
      text: $query,
      prompt: workspace.manageSupported ? "搜索标题与内容" : workspace.kind == .chat ? "搜索对话" : "搜索研究"
    )
    .focused($searching)
    .onExitCommand { query = "" }
    .onChange(of: query) { _, text in workspace.search(text) }
    .padding(.horizontal, 12)
    .padding(.top, 14)
    ScrollView {
      ConversationList(workspace: workspace, query: query)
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
}
