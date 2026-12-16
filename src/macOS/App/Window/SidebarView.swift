import LoomCore
import SwiftUI

/// Left sidebar: page switcher, project filter and the conversation list.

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
      places.padding(.horizontal, 12).padding(.top, 6)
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
      pageRow(
        "设置", symbol: "gearshape", id: "agent-settings", page: .settings,
        trailing: workspace.availableAgents.isEmpty
          ? "未启用 Agent" : "\(workspace.availableAgents.count) 个 Agent 可用")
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

  /// Places you work in besides the conversation list: the resident bot and terminals.
  private var places: some View {
    HStack(spacing: 6) {
      if workspace.botSupported {
        let bot = workspace.bots.first
        let state = bot?.conversation.flatMap { workspace.statuses[$0]?.attention } ?? .idle
        place(
          bot?.name ?? "Bot", id: "open-bot",
          selected: workspace.page == .conversations && workspace.bot(for: workspace.selected) != nil,
          help: "常驻助理：记得你的偏好，可定时做事"
        ) {
          workspace.openBot(bot?.id ?? Bot.defaultID)
        } icon: {
          AgentBadge(agent: bot?.agent ?? .loom, size: 14)
        } trailing: {
          if state != .idle { AttentionIndicator(attention: state, tint: Palette.accent) }
        }
      }
      place("终端", id: "open-terminals", selected: workspace.page == .terminals, help: "原生终端（⌘3）") {
        workspace.page = .terminals
      } icon: {
        Image(systemName: "terminal").font(.system(size: 11, weight: .semibold))
      } trailing: {
        EmptyView()
      }
    }
  }

  private func place<Icon: View, Trailing: View>(
    _ title: String, id: String, selected: Bool, help: String, action: @escaping () -> Void,
    @ViewBuilder icon: () -> Icon, @ViewBuilder trailing: () -> Trailing
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 6) {
        icon()
        Text(title).lineLimit(1)
        trailing()
      }
      .font(Typo.uiMedium)
      .foregroundStyle(selected ? Palette.text : Palette.text2)
      .frame(maxWidth: .infinity)
      .frame(height: 28)
      .background(
        RoundedRectangle(cornerRadius: 7).fill(selected ? Palette.selected : Palette.hover.opacity(0.6)))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(help)
    .accessibilityIdentifier(id)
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
