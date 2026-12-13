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
  @Published private(set) var timelines = [TurnSnapshot]()
  var turns: [Turn] { timelines.map(\.turn) }
  @Published private(set) var earlierMetrics: TurnMetrics?
  @Published private(set) var olderBoundary: String?
  @Published private(set) var loadingOlder = false
  @Published private(set) var recoveringTimeline = false
  private var timelineSupported = false
  private var historyGeneration = 0
  private var historyTask: Task<Void, Never>?
  private var loadedConversation: String?
  /// Per-session scroll/reading anchor preserved across switches without triggering global view refreshes.
  var readingAnchors = TranscriptAnchorStore()
  @Published var kind = Kind.chat
  @Published var selected: String?
  @Published var project: String? {
    didSet { if project != oldValue { newAccess = .ask } }
  }
  private var chatProject: String?
  private var researchProject: String?
  @Published var localAgents = [LocalAgentSettings]()
  @Published var agent = Agent.codex {
    didSet { if agent != oldValue { newAccess = .ask } }
  }
  @Published var model = ""
  @Published private var modelChanges = [String: ChatModelChange]()
  @Published private(set) var chatModelSupported = false

  var canPickChatModel: Bool {
    chatModelSupported && item?.kind == .chat && item?.agent.isCustomACP == false
  }
  var pendingModel: ChatModelChange? { selected.flatMap { modelChanges[$0] } }
  var modelBusy: Bool { turns.last?.status == "running" || selected.map(active.contains) == true }

  func chooseModel(_ name: String?, for conversation: String?) {
    guard conversation == selected else { return }
    guard let conversation else { model = name ?? ""; return }
    guard let item, canPickChatModel, !modelBusy else { return }
    modelChanges[conversation] = name != nil && name == item.model
      ? nil : ChatModelChange(expected: item.model, target: name)
  }

  func cancelModelChange() {
    if let selected, !modelBusy { modelChanges[selected] = nil }
  }

  /// Models each agent reported, loaded when the model picker first opens.
  @Published var modelLists = [Agent: [String]]()
  @Published var modelFailures = [Agent: String]()
  @Published var loadingModels = Set<Agent>()
  @Published private var drafts = [String: String]()
  @Published private var unsent = [String: [String]]()
  @Published private(set) var focusRequest = 0
  @Published var error: String?
  private let clientID = UUID().uuidString
  var currentApprovals: [PermissionRequest] {
    guard let selected, let run = turns.last, run.status == "running" else { return [] }
    return pending.filter { $0.conversation == selected && $0.runID == run.id }
  }
  private var approvalRevision = 0
  func answer(_ request: PermissionRequest, allow: Bool) {
    guard currentApprovals.first?.id == request.id else { return }
    answer(approval: request.id.uuidString, allow: allow)
  }
  @Published var active = Set<String>()
  /// What each conversation needs from the user, from loomd; empty when loomd predates it.
  @Published var statuses = [String: ConversationStatus]()
  /// False once loomd reports it has no `attention` capability; the App then behaves as before.
  private var attentionSupported = false
  @Published private(set) var chatRetrySupported = false
  @Published private(set) var chatQueueSupported = false
  @Published private(set) var queuedTurns = [QueuedTurn]()
  @Published private(set) var projectFiles: ProjectFileIndex?
  private var queueTask: Task<Void, Never>?
  private var fileIndexTask: Task<Void, Never>?
  private var statusRetry = false
  private var statusBaseline = false
  /// Every approval waiting, for the menu bar and notifications.
  @Published var pending = [PermissionRequest]()
  /// Answers an approval by ID, from a notification button.
  func answer(approval id: String, allow: Bool) {
    do {
      let result = try db?.answer(id, allow: allow)
      if result == .conflict || result == .expired { error = "此审批已处理或已过期。" }
      approvalRevision += 1
      pending = try db?.pending(client: clientID) ?? []
      AttentionCenter.shared.withdraw(keeping: pending)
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
      statusRetry = false
    } catch {
      if !statusRetry { self.error = "会话状态同步失败，正在重试。" }
      statusRetry = true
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
  /// A new chat never inherits another conversation's authority.
  @Published private var newAccess = AccessMode.ask
  @Published private var sessionAccess = [String: AccessMode]()
  private let profile = ProcessInfo.processInfo.environment["LOOM_DATA_DIR"] ?? "default"
  var access: AccessMode {
    get {
      guard kind == .chat else { return .read }
      guard let selected else { return newAccess }
      if let mode = sessionAccess[selected] { return mode }
      let key = "chatAccess.\(profile).\(selected)"
      return UserDefaults.standard.string(forKey: key) == AccessMode.auto.rawValue ? .auto : .ask
    }
    set {
      guard kind == .chat, AccessMode.chat.contains(newValue) else { return }
      guard let selected else { newAccess = newValue; return }
      let restored: AccessMode = newValue == .full ? .ask : newValue
      UserDefaults.standard.set(restored.rawValue, forKey: "chatAccess.\(profile).\(selected)")
      sessionAccess[selected] = newValue
    }
  }
  /// The mode a send uses: an agent without the chosen mode falls back to ask.
  func access(for agent: Agent) -> AccessMode { agent.supports(access) ? access : .ask }
  var db: DaemonClient?
  private var polling = false
  private var connected = false
  private var followingRun: String?
  private var legacyCursor = 0
  private var followTask: Task<Void, Never>?
  private var timer: Timer?
  private var hydration: Task<Void, Never>?
  private var generation = 0
  @Published var environmentWarning: String?
  private var revision = ""
  private var draftEdits = [String: UInt64]()
  var item: Conversation? { items.first { $0.id == selected } }
  var draftKey: String { selected ?? "new-\(kind.rawValue)-\(project ?? "none")" }
  var unsentMessage: String? { unsent[draftKey]?.first }
  func insertDraft(_ text: String, append: Bool, recovering: Bool = false) {
    if recovering {
      guard unsentMessage == text else { return }
      unsent[draftKey]?.removeFirst()
    }
    draft = append && !draft.isEmpty ? draft + "\n\n" + text : text
    focusRequest += 1
  }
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
    let approvalsAtStart = approvalRevision
    Task {
      defer { polling = false }
      do {
        let (server, pending) = try await Task.detached {
          (try db.revisionWithCapabilities(), try db.pending(client: client))
        }.value
        guard approvalsAtStart == approvalRevision else { return }
        let attention = server.capabilities.contains("attention")
        let retry = server.capabilities.contains("chatRetry")
        let chatModel = server.capabilities.contains("chatModel")
        let timeline = server.capabilities.contains("chatTimeline")
        let queue = server.capabilities.contains("chatQueue")
        let capabilitiesChanged = !connected || attention != attentionSupported
          || retry != chatRetrySupported || chatModel != chatModelSupported
          || timeline != timelineSupported || queue != chatQueueSupported
        if capabilitiesChanged {
          attentionSupported = attention
          chatRetrySupported = retry
          chatModelSupported = chatModel
          timelineSupported = timeline
          chatQueueSupported = queue
          if !queue { queuedTurns = [] }
          if !attention {
            statuses = [:]
            statusBaseline = false
            statusRetry = false
            AttentionCenter.shared.badge(0)
          }
        }
        connected = true
        let changed = pending.map(\.id) != self.pending.map(\.id)
        if changed {
          self.pending = pending
          AttentionCenter.shared.withdraw(keeping: pending)
        }
        if !capabilitiesChanged, followingRun != nil, server.revision != revision {
          // Text deltas advance the global revision as well. Only refresh the list
          // when something besides the current stream actually changed.
          let old = statuses
          refreshStatuses()
          if statuses != old { items = try db.conversations(kind) }
          if chatQueueSupported { refreshQueue() }
          revision = server.revision
        } else if server.revision != revision || capabilitiesChanged {
          reload(force: capabilitiesChanged)
          refreshAgents()
        } else if changed || statusRetry {
          refreshStatuses()
        } else {
          markVisibleRead()
        }
      } catch {
        connected = false
        self.error = error.localizedDescription
      }
    }
  }
  private func resetHistory() {
    historyGeneration += 1
    historyTask?.cancel()
    historyTask = nil
    followTask?.cancel()
    followTask = nil
    followingRun = nil
    loadedConversation = nil
    olderBoundary = nil
    earlierMetrics = nil
    loadingOlder = false
    recoveringTimeline = false
    timelines = []
    queueTask?.cancel()
    queueTask = nil
    queuedTurns = []
  }

  private func followSelection() {
    followTask?.cancel()
    followingRun = nil
    guard let tail = timelines.last, tail.turn.status == "running", let db else { return }
    let run = tail.turn.id
    let generation = historyGeneration
    let rich = timelineSupported
    let conversation = selected
    legacyCursor = 0
    followingRun = run
    followTask = Task.detached { [weak self] in
      do {
        if rich {
          try await db.followTimeline(tail) { [weak self] update in
            await self?.receive(update, generation: generation)
          }
        } else {
          // An older daemon can only supply labels and plain history.
          var cursor = 0
          try db.follow(run, tick: { try Task.checkCancellation() }, onPage: { [weak self] in
            guard !Task.isCancelled, let id = conversation,
              let page = try? db.history(id), page.last?.id == run else { return }
            let seq = cursor
            Task { @MainActor in
              guard let self, self.historyGeneration == generation, self.followingRun == run,
                seq > self.legacyCursor else { return }
              self.legacyCursor = seq
              self.timelines = page.map(TurnSnapshot.init(legacy:))
            }
          }) { cursor = $0.seq }
          if !Task.isCancelled { await self?.recoverHistory(generation, delay: false) }
        }
      } catch {
        if !Task.isCancelled { await self?.recoverHistory(generation, delay: true) }
      }
    }
  }

  private func receive(_ update: TurnSnapshot, generation: Int) {
    guard historyGeneration == generation, followingRun == update.turn.id,
      timelines.last?.turn.id == update.turn.id else { return }
    timelines[timelines.count - 1] = update
    if update.turn.status != "running" {
      followingRun = nil
      revision = ""
      refreshQueue()
    }
  }

  private func recoverHistory(_ generation: Int, delay: Bool) async {
    guard historyGeneration == generation else { return }
    recoveringTimeline = delay
    if delay { try? await Task.sleep(for: .milliseconds(750)) }
    guard !Task.isCancelled, historyGeneration == generation else { return }
    followingRun = nil
    revision = ""
    loadHistory()
  }

  func loadOlder() {
    guard !loadingOlder, let before = olderBoundary, let id = selected, let db else { return }
    let generation = historyGeneration
    loadingOlder = true
    Task {
      defer { if generation == historyGeneration { loadingOlder = false } }
      do {
        let page = try await Task.detached { try db.recent(id, before: before) }.value
        guard generation == historyGeneration, selected == id, olderBoundary == before else { return }
        timelines.insert(contentsOf: page.snapshots, at: 0)
        earlierMetrics = page.earlier
        olderBoundary = page.older
      } catch {
        if generation == historyGeneration { self.error = error.localizedDescription }
      }
    }
  }

  private func loadHistory() {
    guard let id = selected, let db else { return }
    historyGeneration += 1
    let generation = historyGeneration
    historyTask?.cancel()
    followTask?.cancel()
    followingRun = nil
    loadingOlder = false
    let rich = timelineSupported
    let paginate = kind == .chat
    historyTask = Task {
      do {
        let (snapshots, older, earlier) = try await Task.detached {
          () throws -> ([TurnSnapshot], String?, TurnMetrics?) in
          guard rich else { return (try db.history(id).map(TurnSnapshot.init(legacy:)), nil, nil) }
          var page = try db.recent(id)
          var result = page.snapshots
          // Research citation numbers depend on preceding reports.
          while !paginate, let before = page.older {
            page = try db.recent(id, before: before)
            result.insert(contentsOf: page.snapshots, at: 0)
          }
          return (result, page.older, page.earlier)
        }.value
        guard !Task.isCancelled, selected == id, generation == historyGeneration else { return }
        if loadedConversation == id, let first = snapshots.first,
          let index = timelines.firstIndex(where: { $0.turn.id == first.turn.id }), index > 0 {
          timelines.replaceSubrange(index..., with: snapshots)
        } else {
          timelines = snapshots
          olderBoundary = older
          earlierMetrics = earlier
        }
        loadedConversation = id
        historyTask = nil
        recoveringTimeline = false
        followSelection()
        // A CLI start during the initial fetch can race the polling revision.
        if let status = statuses[id], status.lastTurn != snapshots.last?.turn.id {
          revision = ""
        }
      } catch {
        guard generation == historyGeneration else { return }
        historyTask = nil
        recoveringTimeline = true
        revision = ""
        self.error = error.localizedDescription
      }
    }
  }

  func reload(force: Bool = false) {
    guard let db else { return }
    do {
      revision = try db.revision()
      projects = try db.projects()
      if project == nil && kind == .chat { project = projects.first?.id }
      items = try db.conversations(kind)
      refreshStatuses()
      guard let selected else {
        queuedTurns = []
        refreshProjectFiles()
        return
      }
      refreshQueue()
      refreshProjectFiles()
      let status = statuses[selected]
      if force || !timelineSupported || recoveringTimeline || loadedConversation != selected
        || status?.lastTurn != turns.last?.id || status?.lastStatus != turns.last?.status {
        if historyTask == nil || force { loadHistory() }
      }
    } catch { self.error = error.localizedDescription }
  }
  func select(_ id: String?) {
    page = .conversations
    if id != selected {
      source = nil
      resetHistory()
      newAccess = .ask
    }
    selected = id
    reload()
  }
  func newConversation() {
    if let item { project = item.project }
    newAccess = .ask
    select(nil)
  }
  func change(_ newKind: Kind) {
    page = .conversations
    guard newKind != kind else { newConversation(); return }
    if kind == .chat { chatProject = project } else { researchProject = project }
    kind = newKind
    project = newKind == .chat ? chatProject : researchProject
    newAccess = .ask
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
    do {
      try db?.stop(run)
      refreshQueue()
    } catch { self.error = error.localizedDescription }
  }

  func refreshQueue() {
    guard chatQueueSupported, let id = selected, let db else {
      if !queuedTurns.isEmpty { queuedTurns = [] }
      return
    }
    queueTask?.cancel()
    queueTask = Task {
      do {
        let items = try await Task.detached { try db.queuedTurns(id) }.value
        guard !Task.isCancelled, selected == id else { return }
        if items != queuedTurns { queuedTurns = items }
      } catch {
        // Keep last known queue on transient poll failure; revision retry will reconcile.
      }
    }
  }

  func refreshProjectFiles(force: Bool = false) {
    guard let path = projectPath else {
      fileIndexTask?.cancel()
      projectFiles = nil
      return
    }
    let canonical = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
    if !force, projectFiles?.rootPath == canonical { return }
    fileIndexTask?.cancel()
    fileIndexTask = Task {
      let scanned = await Task.detached(priority: .utility) {
        ProjectFileIndex.scan(root: URL(fileURLWithPath: path))
      }.value
      guard !Task.isCancelled, self.projectPath == path else { return }
      self.projectFiles = scanned
    }
  }

  func fileCandidates(for query: String, limit: Int = 8) -> [ProjectFileCandidate] {
    projectFiles?.filter(query: query, limit: limit) ?? []
  }

  func enqueue() {
    guard chatQueueSupported, let db, let id = selected, let c = item else { return }
    let question = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !question.isEmpty else { return }
    let change = modelChanges[id]
    if change != nil, !canPickChatModel {
      self.error = "后台暂不支持切换模型，请撤销选择后再排队。"
      return
    }
    let mode = c.kind == .chat ? access(for: c.agent) : AccessMode.read
    let oldKey = draftKey
    let submittedDraft = drafts[oldKey]
    let editAtSubmission = draftEdits[id, default: 0]
    drafts[oldKey] = ""
    Task {
      do {
        _ = try await readySettings(c.agent)
        let queued = try await Task.detached(priority: .userInitiated) {
          try db.enqueueTurn(
            id, question: question, access: mode, modelChange: change, interactive: true)
        }.value
        if change != nil { modelChanges[id] = nil }
        if selected == id, !queuedTurns.contains(where: { $0.id == queued.id }) {
          queuedTurns.append(queued)
        }
        refreshQueue()
      } catch {
        self.error = error.localizedDescription
        if let submittedDraft {
          if draftEdits[id, default: 0] == editAtSubmission, drafts[id, default: ""].isEmpty {
            drafts[id] = submittedDraft
          } else {
            unsent[id, default: []].append(submittedDraft)
          }
        }
      }
    }
  }

  func updateQueuedTurn(_ item: QueuedTurn, question: String, resume: Bool = false) {
    guard chatQueueSupported, let db else { return }
    let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    Task {
      do {
        let updated = try await Task.detached(priority: .userInitiated) {
          try db.updateQueuedTurn(
            item.id, question: trimmed, resume: resume, interactive: true)
        }.value
        if let idx = queuedTurns.firstIndex(where: { $0.id == updated.id }) {
          queuedTurns[idx] = updated
        }
        refreshQueue()
        if resume { reload(force: selected == updated.conversation) }
      } catch {
        self.error = error.localizedDescription
      }
    }
  }

  func cancelQueuedTurn(_ item: QueuedTurn, recallToDraft: Bool = false) {
    guard chatQueueSupported, let db else { return }
    Task {
      do {
        let removed = try await Task.detached(priority: .userInitiated) {
          try db.cancelQueuedTurn(item.id)
        }.value
        queuedTurns.removeAll { $0.id == removed.id }
        if recallToDraft {
          insertDraft(removed.question, append: !draft.isEmpty)
        }
        refreshQueue()
      } catch {
        self.error = error.localizedDescription
      }
    }
  }

  func resumeQueue() {
    guard chatQueueSupported, let db, let id = selected else { return }
    Task {
      do {
        let items = try await Task.detached(priority: .userInitiated) {
          try db.resumeQueue(id, interactive: true)
        }.value
        if selected == id { queuedTurns = items }
        reload(force: selected == id)
      } catch {
        self.error = error.localizedDescription
      }
    }
  }
  func send(retry: Turn? = nil) {
    guard let db else { return }
    let question = retry?.question ?? draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !question.isEmpty else { return }
    do {
      let oldKey = draftKey
      guard selected == nil || item != nil else { throw LoomError("请重新选择要继续的会话。") }
      if let retry {
        guard let selected, !active.contains(selected), turns.last?.id == retry.id,
          kind == .research || chatRetrySupported else { return }
      }
      let creating = selected == nil
      let c =
        try item
        ?? db.create(kind, project: project, agent: agent, model: model.isEmpty ? nil : model)
      let id = c.id
      guard !active.contains(id) else { return }
      let change = modelChanges[id]
      if change != nil, !canPickChatModel {
        throw LoomError("后台暂不支持切换模型，请撤销选择后再发送。")
      }
      let mode = c.kind == .chat ? access(for: c.agent) : AccessMode.read
      active.insert(id)
      let submittedDraft = drafts[oldKey]
      let editAtSubmission = draftEdits[id, default: 0]
      if retry == nil { drafts[oldKey] = "" }
      if creating { resetHistory() }
      selected = id
      if creating {
        if c.kind == .chat { access = mode }
        newAccess = .ask
      }
      reload()
      Task {
        do {
          _ = try await readySettings(c.agent)
          _ = try await Task.detached(priority: .userInitiated) {
            try db.start(
              id, question: question, access: mode, interactive: true, retryOf: retry?.id,
              modelChange: change)
          }.value
          if change != nil { modelChanges[id] = nil }
        } catch {
          self.error = error.localizedDescription
          if retry == nil, let submittedDraft {
            if draftEdits[id, default: 0] == editAtSubmission, drafts[id, default: ""].isEmpty {
              drafts[id] = submittedDraft
            } else {
              unsent[id, default: []].append(submittedDraft)
            }
          }
        }
        active.remove(id)
        reload(force: selected == id)
      }
    } catch { self.error = error.localizedDescription }
  }
}
