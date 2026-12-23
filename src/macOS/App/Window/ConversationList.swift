import LoomCore
import SwiftUI

/// The sidebar's conversation list: pinned, by project and archived conversations, each row with
/// its menu, and full-text search results in their place while the user searches.
struct ConversationList: View {
  @ObservedObject var workspace: Workspace
  let query: String
  @State private var collapsed = Set<String>()
  @State private var showsArchived = false

  var body: some View {
    // Relative times move on without waiting for a change in the data.
    TimelineView(.periodic(from: .now, by: 60)) { context in
      // Two stacks: results and rows share conversation ids, and one lazy stack would reuse rows.
      if let matches = workspace.matches, !query.isEmpty {
        LazyVStack(alignment: .leading, spacing: 1) { results(matches) }.id("results")
      } else {
        LazyVStack(alignment: .leading, spacing: 1) { groups(now: context.date) }.id("groups")
      }
    }
  }

  // MARK: Search results

  @ViewBuilder private func results(_ matches: [ConversationMatch]) -> some View {
    if matches.isEmpty {
      placeholder("没有匹配的对话", symbol: "magnifyingglass")
    }
    ForEach(matches) { match in
      Button { workspace.open(match) } label: {
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 6) {
            Image(systemName: match.kind.symbol).font(.system(size: 10)).foregroundStyle(Palette.text3)
              .frame(width: 14)
            Text(highlighted(match.title.nilIfEmpty ?? "未命名")).lineLimit(1)
            Spacer(minLength: 0)
            if match.archived {
              Text("已归档").font(Typo.caption).foregroundStyle(Palette.text3)
            }
          }
          if match.field != .title {
            Text(highlighted(Self.plain(match.snippet)))
              .font(Typo.caption).foregroundStyle(Palette.text2)
              .lineLimit(2).multilineTextAlignment(.leading)
          }
        }
        .padding(.vertical, 6)
      }
      .buttonStyle(RowButtonStyle(selected: isOpen(match.conversation)))
      .accessibilityIdentifier("search-result-" + match.conversation)
    }
  }

  /// Snippets come from Markdown answers; the marks only add noise in two lines.
  private static func plain(_ text: String) -> String {
    text.replacingOccurrences(of: #"\*\*|`|^#+ "#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #"\]\([^)]*\)?"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: "[", with: "")
  }

  private func highlighted(_ text: String) -> AttributedString {
    var result = AttributedString(text)
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if let range = result.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) {
      result[range].foregroundColor = Palette.accent
      result[range].inlinePresentationIntent = .stronglyEmphasized
    }
    return result
  }

  // MARK: Groups

  @ViewBuilder private func groups(now: Date) -> some View {
    let all = visible
    let pinned = all.filter { $0.pinned == true && $0.archived != true }
    let rest = all.filter { $0.pinned != true && $0.archived != true }
    let archived = all.filter { $0.archived == true }
    if all.isEmpty {
      placeholder(
        !query.isEmpty ? "没有匹配的对话" : workspace.kind == .chat ? "还没有对话" : "还没有研究",
        symbol: query.isEmpty ? "tray" : "magnifyingglass")
    }
    if !pinned.isEmpty { group("pinned", "置顶", pinned, now: now) }
    ForEach(workspace.projects.filter { $0.worktree == nil }) { p in
      let items = rest.filter { $0.project == p.id }
      let trees = shownWorktrees(p.id, rest)
      if !items.isEmpty || !trees.isEmpty {
        group(p.id, p.name, items, now: now, project: p, trees: trees, rest: rest)
      }
    }
    let loose = rest.filter { $0.project == nil }
    if !loose.isEmpty { group("-", "无项目", loose, now: now) }
    if !archived.isEmpty {
      heading("已归档", count: archived.count, open: showsArchived || !query.isEmpty) {
        showsArchived.toggle()
      }
      .accessibilityIdentifier("archived-toggle")
      if showsArchived || !query.isEmpty { rows(archived, now: now) }
    }
  }

  /// Conversations that need the user come first; within a state, latest activity first.
  private var visible: [Conversation] {
    let states = workspace.statuses
    let bots = workspace.botConversationIDs
    // Bot conversations (in bot workspaces) open from the Bot row, not from this list.
    let user = Set(workspace.userProjects.map(\.id))
    return workspace.items.enumerated().filter { _, c in
      (c.project.map(user.contains) ?? true) && !bots.contains(c.id)
        && (query.isEmpty || c.title.localizedCaseInsensitiveContains(query))
    }
    .sorted {
      let a = states[$0.element.id], b = states[$1.element.id]
      return (a?.attention ?? .idle, -(a?.activity ?? 0), $0.offset)
        < (b?.attention ?? .idle, -(b?.activity ?? 0), $1.offset)
    }
    .map(\.element)
  }

  /// A project's worktrees: in Chat all of them, so an empty one can be started in; elsewhere,
  /// and once removed, only those with conversations.
  private func shownWorktrees(_ parent: String, _ rest: [Conversation]) -> [Project] {
    workspace.projects.filter { tree in
      guard let link = tree.worktree, link.parent == parent else { return false }
      if rest.contains(where: { $0.project == tree.id }) { return true }
      return !link.removed && workspace.kind == .chat && query.isEmpty
    }
  }

  @ViewBuilder private func group(
    _ key: String, _ name: String, _ items: [Conversation], now: Date, project: Project? = nil,
    trees: [Project] = [], rest: [Conversation] = []
  ) -> some View {
    let open = !collapsed.contains(key) || !query.isEmpty
    let inside = items.count + rest.filter { c in trees.contains { $0.id == c.project } }.count
    ListHeading(
      name: name, count: inside, open: open,
      // With worktrees below, the project's own branch tells its rows apart from theirs.
      branch: trees.isEmpty ? nil : workspace.head(project?.id)?.label,
      add: project.map { p in { workspace.start(in: p.id) } }
    ) { toggle(key) }
    .contextMenu {
      if let project, workspace.worktreesSupported, workspace.head(project.id) != nil {
        Button("新建 Worktree…", systemImage: "arrow.triangle.branch") {
          workspace.worktreeDialog = .create(project: project.id, starts: true)
        }
        Button("管理 Worktree…", systemImage: "slider.horizontal.3") {
          workspace.worktreeDialog = .manage(project: project.id)
        }
      }
    }
    if open {
      rows(items, now: now)
      ForEach(trees) { tree in
        let own = rest.filter { $0.project == tree.id }
        let shown = !collapsed.contains(tree.id) || !query.isEmpty
        let removed = tree.worktree?.removed == true
        ListHeading(
          name: tree.name, count: own.count, open: shown,
          branch: removed ? "已移除" : workspace.head(tree.id)?.label ?? "目录不在", worktree: true,
          add: removed ? nil : { workspace.start(in: tree.id) }
        ) { toggle(tree.id) }
        .contextMenu {
          if !removed {
            Button("在 Finder 中显示", systemImage: "folder") { workspace.reveal(tree.path) }
          }
          Button("合并、移除或管理…", systemImage: "slider.horizontal.3") {
            workspace.worktreeDialog = .manage(project: key)
          }
        }
        .accessibilityIdentifier("sidebar-worktree-" + tree.name)
        if shown {
          Group {
            if own.isEmpty {
              Button { workspace.start(in: tree.id) } label: {
                Text("开始第一个对话").foregroundStyle(Palette.text3)
              }
              .buttonStyle(RowButtonStyle())
            } else {
              rows(own, now: now)
            }
          }
          .padding(.leading, 12)
        }
      }
    }
  }

  private func toggle(_ key: String) {
    if collapsed.contains(key) { collapsed.remove(key) } else { collapsed.insert(key) }
  }

  private func heading(
    _ name: String, count: Int, open: Bool, toggle: @escaping () -> Void
  ) -> some View {
    ListHeading(name: name, count: count, open: open, toggle: toggle)
  }

  private func rows(_ items: [Conversation], now: Date) -> some View {
    ForEach(items) { item in
      ConversationRow(workspace: workspace, item: item, now: now, selected: isOpen(item.id))
    }
  }

  private func isOpen(_ id: String) -> Bool {
    id == workspace.selected && workspace.page == .conversations
  }

  private func placeholder(_ text: String, symbol: String) -> some View {
    VStack(spacing: 6) {
      Image(systemName: symbol).font(.system(size: 18))
      Text(text).font(Typo.caption)
    }
    .foregroundStyle(Palette.text3)
    .frame(maxWidth: .infinity)
    .padding(.top, 36)
  }
}

/// Heading of a group: a project, or a worktree with its mark and branch. Pointing at it offers
/// a new conversation there.
private struct ListHeading: View {
  let name: String
  let count: Int
  let open: Bool
  var branch: String? = nil
  var worktree = false
  var add: (() -> Void)? = nil
  let toggle: () -> Void
  @State private var hovering = false

  var body: some View {
    Button {
      withAnimation(.snappy(duration: 0.2)) { toggle() }
    } label: {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        if worktree {
          Image(systemName: "arrow.triangle.branch").font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(Palette.accent)
        }
        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 6) {
            Text(name).lineLimit(1).truncationMode(.middle)
              .foregroundStyle(worktree ? Palette.accent : Palette.text3)
            Image(systemName: "chevron.right")
              .font(.system(size: 8, weight: .bold))
              .rotationEffect(.degrees(open ? 90 : 0))
          }
          // A worktree's branch gets its own line: beside the name both would be cut short.
          if worktree, let branch {
            Text(branch).font(Typo.caption).lineLimit(1).truncationMode(.middle)
          }
        }
        .layoutPriority(1)
        Spacer(minLength: 4)
        Group {
          if !open {
            Text("\(count)").monospacedDigit()
          } else if !worktree, let branch {
            Text(branch).font(Typo.caption).lineLimit(1).truncationMode(.middle)
          }
        }
        .opacity(hovering && add != nil ? 0 : 1)
      }
      .font(Typo.section)
      .foregroundStyle(Palette.text3)
      .padding(.horizontal, 10)
      .frame(height: worktree ? 38 : 26)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .overlay(alignment: .trailing) {
      if hovering, let add {
        Button(action: add) { Image(systemName: "plus").font(.system(size: 11, weight: .semibold)) }
          .buttonStyle(IconButtonStyle(size: 22))
          .padding(.trailing, 4)
          .help("在这里新建对话")
          .accessibilityLabel("在 \(name) 新建对话")
      }
    }
    .onHover { hovering = $0 }
    .padding(.leading, worktree ? 2 : 0)
    .padding(.top, worktree ? 2 : 6)
    .help(branch.map { "\(name) · \($0)" } ?? name)
    .accessibilityValue(open ? "已展开" : "已收起")
  }
}

/// One conversation: title, then its state or how long ago it was active. Pointing at the row
/// swaps that for a menu button; the same menu opens with a right click.
private struct ConversationRow: View {
  @ObservedObject var workspace: Workspace
  let item: Conversation
  let now: Date
  let selected: Bool
  @State private var hovering = false

  private var state: Attention {
    workspace.statuses[item.id]?.attention ?? (workspace.active.contains(item.id) ? .running : .idle)
  }

  var body: some View {
    let managed = workspace.canManage(item)
    Button { workspace.select(item.id) } label: {
      HStack(spacing: 8) {
        AgentBadge(agent: item.agent, size: 14)
        Text(item.title.isEmpty ? "未命名" : item.title).lineLimit(1).truncationMode(.tail)
        Spacer(minLength: 0)
        Group {
          if state != .idle {
            AttentionIndicator(attention: state, tint: Palette.accent)
              .accessibilityIdentifier("sidebar-status-" + item.id)
          } else if let updated = item.updated {
            Text(RelativeTime.short(updated, now: now))
              .font(Typo.caption).foregroundStyle(Palette.text3).fixedSize()
          }
        }
        // Keeps its width, so the title does not move when the menu button shows.
        .opacity(hovering && managed ? 0 : 1)
      }
    }
    .buttonStyle(RowButtonStyle(selected: selected))
    .help(item.title)
    .accessibilityIdentifier("conversation-" + item.id)
    .overlay(alignment: .trailing) {
      if hovering && managed {
        Menu { ConversationMenu(workspace: workspace, item: item) } label: {
          Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Palette.text2)
            .frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .padding(.trailing, 4)
        .accessibilityLabel("管理对话")
      }
    }
    .onHover { hovering = $0 }
    .contextMenu { if managed { ConversationMenu(workspace: workspace, item: item) } }
  }
}

/// Rename, pin, archive and delete; shared by the sidebar rows and the conversation header.
struct ConversationMenu: View {
  @ObservedObject var workspace: Workspace
  let item: Conversation
  var body: some View {
    let pinned = item.pinned == true, archived = item.archived == true
    Button("重命名…", systemImage: "pencil") { workspace.renaming = item }
    if !archived {
      Button(pinned ? "取消置顶" : "置顶", systemImage: pinned ? "pin.slash" : "pin") {
        workspace.pin(item, !pinned)
      }
    }
    Button(archived ? "取消归档" : "归档", systemImage: archived ? "tray.and.arrow.up" : "archivebox") {
      workspace.archive(item, !archived)
    }
    if workspace.tasksSupported, workspace.bot(for: item.id) == nil, workspace.task(of: item.id) == nil {
      TaskLinkMenu(workspace: workspace, item: item)
    }
    Divider()
    Button("删除…", systemImage: "trash", role: .destructive) { workspace.deleting = item }
  }
}

/// The rename dialog and the delete confirmation, attached once to the window.
struct ConversationDialogs: ViewModifier {
  @ObservedObject var workspace: Workspace
  @State private var title = ""

  func body(content: Content) -> some View {
    content
      .alert("重命名对话", isPresented: shown(\.renaming), presenting: workspace.renaming) { item in
        TextField("标题", text: $title)
        Button("取消", role: .cancel) {}
        Button("保存") { workspace.rename(item, to: title) }
      }
      .onChange(of: workspace.renaming) { _, item in if let item { title = item.title } }
      .confirmationDialog(
        "删除「\(workspace.deleting?.title.nilIfEmpty ?? "未命名")」？",
        isPresented: shown(\.deleting), presenting: workspace.deleting
      ) { item in
        Button("删除", role: .destructive) { workspace.delete(item) }
        Button("取消", role: .cancel) {}
      } message: { _ in
        Text("提问、回答和改动记录会永久删除，无法恢复。项目里的文件不受影响。只想收起来的话，可以改用归档。")
      }
  }

  private func shown(_ key: ReferenceWritableKeyPath<Workspace, Conversation?>) -> Binding<Bool> {
    Binding(get: { workspace[keyPath: key] != nil }, set: { if !$0 { workspace[keyPath: key] = nil } })
  }
}

/// Short relative times for list rows: 刚刚, 5 分钟, 3 小时, 昨天, 4 天, 12/3.
enum RelativeTime {
  static func short(_ time: Double, now: Date = .now) -> String {
    let date = Date(timeIntervalSince1970: time)
    let seconds = now.timeIntervalSince(date)
    if seconds < 60 { return "刚刚" }
    if seconds < 3600 { return "\(Int(seconds / 60)) 分钟" }
    let calendar = Calendar.current
    let days = calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)
    ).day ?? 0
    if days <= 0 { return "\(Int(seconds / 3600)) 小时" }
    if days == 1 { return "昨天" }
    if days < 7 { return "\(days) 天" }
    let parts = calendar.dateComponents([.year, .month, .day], from: date)
    let sameYear = parts.year == calendar.component(.year, from: now)
    return sameYear
      ? "\(parts.month ?? 0)/\(parts.day ?? 0)" : "\(parts.year ?? 0)/\(parts.month ?? 0)"
  }
}
