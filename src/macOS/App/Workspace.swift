import AppKit
import LoomCore
import SwiftUI

/// Top-level destinations of the single Loom window.
enum Page: Hashable { case conversations, terminals, settings }

/// Source lines selected from a research report, shown in the source pane.
struct SourcePreview {
  let turn: String
  let citation: Citation?
  let title: String
  let text: String
  var changed = false
  var failed = false
}

@MainActor final class Workspace: ObservableObject {
  @Published var page = Page.conversations
  @Published var source: SourcePreview?
  @Published var sidebarVisible = true
  /// Terminal session shown on the terminal page; kept across page switches.
  @Published var terminal: String?
  /// Set by a failure card: the terminal page starts this agent's login, the settings page checks it.
  @Published var loginAgent: Agent?
  @Published var checkAgent: Agent?
  @Published var projects = [Project]()
  @Published var items = [Conversation]()
  @Published var turns = [Turn]()
  @Published var kind = Kind.chat
  @Published var selected: String?
  @Published var project: String?
  @Published var localAgents = [LocalAgentSettings]()
  @Published var agent = Agent.codex
  @Published var model = ""
  /// Models each agent reported, loaded when the model picker first opens.
  @Published var modelLists = [Agent: [String]]()
  @Published var modelFailures = [Agent: String]()
  @Published var loadingModels = Set<Agent>()
  @Published var drafts = [String: String]()
  @Published var error: String?
  private let clientID = UUID().uuidString
  @Published var permission: PermissionRequest?
  func answer(_ request: PermissionRequest, allow: Bool) {
    do {
      let result = try db?.answer(request.id.uuidString, allow: allow)
      if result == .conflict || result == .expired { error = "此审批已处理或已过期。" }
      permission = try db?.pending(client: clientID).first
    } catch { self.error = error.localizedDescription }
  }
  @Published var active = Set<String>()
  /// What each conversation needs from the user, from loomd; empty when loomd predates it.
  @Published var statuses = [String: ConversationStatus]()
  /// False once loomd reports it has no `attention` capability; the App then behaves as before.
  private var attentionSupported = true
  private var statusBaseline = false
  /// Every approval waiting, for the menu bar and notifications.
  @Published var pending = [PermissionRequest]()
  /// Answers an approval by ID, from a notification button.
  func answer(approval id: String, allow: Bool) {
    do {
      let result = try db?.answer(id, allow: allow)
      if result == .conflict || result == .expired { error = "此审批已处理或已过期。" }
      pending = try db?.pending(client: clientID) ?? []
      permission = pending.first
      refreshStatuses()
    } catch { self.error = error.localizedDescription }
  }
  /// Brings the window forward on a conversation, from a notification or the menu bar.
  func open(_ id: String, kind target: Kind) {
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
    if kind != target { change(target) }
    select(id)
  }
  /// The conversation the user is looking at right now, if any.
  var visibleConversation: String? {
    NSApp.isActive && page == .conversations ? selected : nil
  }
  var approvalCount: Int { statuses.values.reduce(0) { $0 + $1.approvals } }
  /// Conversations that want the user, most urgent first.
  var needingAttention: [ConversationStatus] {
    statuses.values.filter { $0.attention != .idle }
      .sorted { ($0.attention, -$0.activity) < ($1.attention, -$1.activity) }
  }
  func refreshStatuses() {
    guard attentionSupported, connected, let db else { return }
    do {
      apply(try db.statuses())
    } catch {
      // An older loomd: keep the window working without states.
      attentionSupported = false
      statuses = [:]
    }
  }
  private func apply(_ list: [ConversationStatus]) {
    let alerts = AttentionAlert.changes(from: statuses, to: list, visible: visibleConversation)
    let latest = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    if latest != statuses { statuses = latest }
    let center = AttentionCenter.shared
    center.workspace = self
    center.badge(approvalCount)
    if statusBaseline, !alerts.isEmpty {
      center.post(alerts, pending: pending)
    }
    statusBaseline = true
    markVisibleRead()
  }
  /// Seeing a finished turn on screen marks it read; a running one stays unread until seen done.
  func markVisibleRead() {
    guard let id = visibleConversation, let s = statuses[id],
      [.unread, .failed].contains(s.attention), let turn = s.lastTurn, let db
    else { return }
    do {
      try db.markRead(id, turn: turn)
      var seen = s
      seen.attention = .idle
      statuses[id] = seen
    } catch { self.error = error.localizedDescription }
  }
  /// Who decides approvals in Chat. Ask and auto are remembered; full access lasts until relaunch.
  @Published var access: AccessMode =
    UserDefaults.standard.string(forKey: "accessMode").flatMap(AccessMode.init(rawValue:))
    .flatMap { AccessMode.chat.contains($0) && $0 != .full ? $0 : nil } ?? .ask
  {
    didSet { if access != .full { UserDefaults.standard.set(access.rawValue, forKey: "accessMode") } }
  }
  /// The mode a send uses: an agent without the chosen mode falls back to ask.
  func access(for agent: Agent) -> AccessMode { agent.supports(access) ? access : .ask }
  var db: DaemonClient?
  private var polling = false
  private var connected = false
  private var followingRun: String?
  private var followTask: Task<Void, Never>?
  private var timer: Timer?
  private var hydration: Task<Void, Never>?
  private var generation = 0
  @Published var environmentWarning: String?
  private var revision = ""
  private var draftEdits = [String: UInt64]()
  var item: Conversation? { items.first { $0.id == selected } }
  var draftKey: String { selected ?? "new-" + kind.rawValue }
  var draft: String {
    get { drafts[draftKey, default: ""] }
    set {
      drafts[draftKey] = newValue
      draftEdits[draftKey, default: 0] += 1
    }
  }
  init() {
    do {
      db = try DaemonClient()
      hydrateEnvironment()
      refreshIfChanged()
    } catch { self.error = error.localizedDescription }
    timer = .scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.refreshIfChanged() }
    }
  }
  var availableAgents: [LocalAgentSettings] { localAgents.filter(\.available) }
  var composers: [LocalAgentSettings] {
    availableAgents.filter { kind == .chat || !$0.agent.isCustomACP }
  }
  var terminalAgents: [LocalAgentSettings] { availableAgents.filter { !$0.agent.isCustomACP } }
  var selectedAgent: LocalAgentSettings? {
    if item == nil && kind == .research && agent.isCustomACP { return nil }
    return localAgents.first { $0.agent == (item?.agent ?? agent) }
  }
  func hydrateEnvironment(refresh: Bool = false) {
    generation += 1
    let token = generation
    hydration = Task {
      let snapshot = await ShellEnvironment.shared.snapshot(refresh: refresh)
      guard generation == token else { return }
      db?.useEnvironment(snapshot)
      environmentWarning = snapshot.warning
      refreshAgents()
    }
  }
  func loadModels(_ agent: Agent, refresh: Bool = false) {
    guard let db, !loadingModels.contains(agent), refresh || modelLists[agent] == nil else { return }
    loadingModels.insert(agent)
    modelFailures[agent] = nil
    Task {
      await hydration?.value
      do {
        modelLists[agent] = try await Task.detached { try db.models(agent) }.value
      } catch {
        modelFailures[agent] = error.localizedDescription
      }
      loadingModels.remove(agent)
    }
  }
  func readySettings(_ agent: Agent) async throws -> LocalAgentSettings {
    await hydration?.value
    guard let db else { throw LoomError("资料库不可用。") }
    db.useEnvironment(await ShellEnvironment.shared.snapshot())
    return try db.agentSettings(agent)
  }
  func refreshAgents() {
    guard connected, let db else { return }
    do {
      let settings = try db.localAgents()
      if settings != localAgents { localAgents = settings }
      if !composers.contains(where: { $0.agent == agent }), let first = composers.first {
        agent = first.agent
        model = ""
      }
    } catch { self.error = error.localizedDescription }
  }
  func refreshIfChanged() {
    guard !polling, let db else { return }
    polling = true
    let client = clientID
    Task {
      defer { polling = false }
      do {
        let (latest, pending) = try await Task.detached {
          (try db.revision(), try db.pending(client: client))
        }.value
        connected = true
        permission = pending.first
        let changed = pending.map(\.id) != self.pending.map(\.id)
        if changed { self.pending = pending }
        if latest != revision {
          reload()
          refreshAgents()
        } else if changed {
          refreshStatuses()
          AttentionCenter.shared.withdraw(keeping: pending)
        } else {
          markVisibleRead()
        }
      } catch { self.error = error.localizedDescription }
    }
  }
  private func followSelection() {
    let run = turns.last.flatMap { $0.status == "running" ? $0.id : nil }
    guard followingRun != run else { return }
    followTask?.cancel()
    followingRun = run
    guard let run, let db else { return }
    followTask = Task.detached { [weak self] in
      do {
        try db.follow(
          run, tick: { try Task.checkCancellation() },
          onPage: { [weak self] in
            Task { @MainActor in
              guard let self, self.followingRun == run else { return }
              self.reload()
            }
          }
        ) { _ in }
        if !Task.isCancelled { await self?.reload() }
      } catch {
        if !Task.isCancelled { await self?.subscriptionFailed(run) }
      }
    }
  }
  private func subscriptionFailed(_ run: String) {
    if followingRun == run {
      followingRun = nil
      revision = ""
    }
  }
  func reload() {
    guard let db else { return }
    do {
      revision = try db.revision()
      projects = try db.projects()
      if project == nil && kind == .chat { project = projects.first?.id }
      items = try db.conversations(kind)
      turns = try selected.map(db.history) ?? []
      followSelection()
      refreshStatuses()
    } catch { self.error = error.localizedDescription }
  }
  func select(_ id: String?) {
    page = .conversations
    if id != selected { source = nil }
    selected = id
    reload()
  }
  func change(_ newKind: Kind) {
    page = .conversations
    kind = newKind
    if !composers.contains(where: { $0.agent == agent }), let first = composers.first {
      agent = first.agent
      model = ""
    }
    select(nil)
  }
  var projectName: String? {
    let id = item.map(\.project) ?? project
    return projects.first { $0.id == id }?.name
  }
  func openSource(_ turn: Turn, _ ref: Citation) {
    do {
      guard let db else { throw LoomError("资料库不可用。") }
      let result = try db.source(turn.id, citation: ref)
      source = SourcePreview(
        turn: turn.id, citation: ref, title: ref.id, text: result.text, changed: result.changed)
    } catch {
      source = SourcePreview(
        turn: turn.id, citation: ref, title: ref.id, text: error.localizedDescription, failed: true)
    }
  }
  var projectPath: String? {
    let id = item.map(\.project) ?? project
    return projects.first { $0.id == id }?.path
  }
  func addProject() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.prompt = "Open Project"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      project = try db?.register(url.path).id
      reload()
    } catch { self.error = error.localizedDescription }
  }
  func stop(_ runID: String? = nil) {
    guard let run = runID ?? turns.last.flatMap({ $0.status == "running" ? $0.id : nil }) else {
      return
    }
    do { try db?.stop(run) } catch { self.error = error.localizedDescription }
  }
  func send(retry: Turn? = nil) {
    guard let db else { return }
    let question = retry?.question ?? draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !question.isEmpty else { return }
    do {
      let oldKey = draftKey
      guard selected == nil || item != nil else { throw LoomError("请重新选择要继续的会话。") }
      let c =
        try item
        ?? db.create(kind, project: project, agent: agent, model: model.isEmpty ? nil : model)
      let id = c.id
      guard !active.contains(id) else { return }
      let mode = c.kind == .chat ? access(for: c.agent) : AccessMode.read
      active.insert(id)
      let submittedDraft = drafts[oldKey]
      let editAtSubmission = draftEdits[id, default: 0]
      if retry == nil { drafts[oldKey] = "" }
      selected = id
      reload()
      Task {
        do {
          _ = try await readySettings(c.agent)
          _ = try await Task.detached(priority: .userInitiated) {
            try db.start(
              id, question: question, access: mode, interactive: true, retryOf: retry?.id)
          }.value
        } catch {
          self.error = error.localizedDescription
          if retry == nil, draftEdits[id, default: 0] == editAtSubmission,
            drafts[id, default: ""].isEmpty
          {
            drafts[id] = submittedDraft
          }
        }
        active.remove(id)
        reload()
      }
    } catch { self.error = error.localizedDescription }
  }
}
