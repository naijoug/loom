import AppKit
import LoomCore
import SwiftUI

@MainActor final class Workspace: ObservableObject {
  @Published var projects = [Project]()
  @Published var items = [Conversation]()
  @Published var turns = [Turn]()
  @Published var kind = Kind.chat
  @Published var selected: String?
  @Published var project: String?
  @Published var localAgents = [LocalAgentSettings]()
  @Published var agent = Agent.codex
  @Published var model = ""
  @Published var drafts = [String: String]()
  @Published var error: String?
  let approvals = PermissionBroker()
  @Published var permission: PermissionRequest?
  func syncPermissions() { permission = approvals.pending.first }
  func answer(_ request: PermissionRequest, allow: Bool) {
    if db?.answerPermission(request, allow: allow) == .storageFailure {
      error = "无法保存审批结果，本次操作已拒绝。"
    }
    syncPermissions()
  }
  @Published var active = Set<String>()
  @Published var writeAccess = false
  var db: Store?
  private var stops = [String: Cancellation]()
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
      db = try Store()
      refreshAgents()
      hydrateEnvironment()
      reload()
    } catch { self.error = error.localizedDescription }
    approvals.onPresent { [weak self] _ in Task { @MainActor in self?.syncPermissions() } }
    timer = .scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.refreshIfChanged() }
    }
  }
  var availableAgents: [LocalAgentSettings] { localAgents.filter(\.available) }
  var selectedAgent: LocalAgentSettings? {
    localAgents.first { $0.agent == (item?.agent ?? agent) }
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
  func readySettings(_ agent: Agent) async throws -> LocalAgentSettings {
    await hydration?.value
    guard let db else { throw LoomError("资料库不可用。") }
    db.useEnvironment(await ShellEnvironment.shared.snapshot())
    return try db.agentSettings(agent)
  }
  func refreshAgents() {
    guard let db else { return }
    do {
      let settings = try db.localAgents()
      if settings != localAgents { localAgents = settings }
      if !availableAgents.contains(where: { $0.agent == agent }), let first = availableAgents.first
      {
        agent = first.agent
        model = ""
      }
    } catch { self.error = error.localizedDescription }
  }
  func refreshIfChanged() {
    if permission != nil { syncPermissions() }
    guard let db else { return }
    do {
      if try db.revision() != revision {
        reload()
      } else if let item, turns.last?.status == "running", !active.contains(item.id),
        try db.recoverIfAbandoned(item)
      {
        reload()
      }
    } catch { self.error = error.localizedDescription }
  }
  func reload() {
    guard let db else { return }
    do {
      revision = try db.revision()
      projects = try db.projects()
      if project == nil && kind == .chat { project = projects.first?.id }
      items = try db.conversations(kind)
      turns = try selected.map(db.history) ?? []
    } catch { self.error = error.localizedDescription }
  }
  func select(_ id: String?) {
    selected = id
    writeAccess = false
    reload()
  }
  func change(_ newKind: Kind) {
    kind = newKind
    select(nil)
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
  func stop() {
    if let selected {
      stops[selected]?.cancel()
      db?.interruptSession(selected)
    }
  }
  func send(retry: Turn? = nil) {
    guard let db else { return }
    let question = retry?.question ?? draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !question.isEmpty else { return }
    do {
      let oldKey = draftKey
      let c =
        try item
        ?? db.create(kind, project: project, agent: agent, model: model.isEmpty ? nil : model)
      let id = c.id
      guard !active.contains(id) else { return }
      let writable = writeAccess && c.kind == .chat
      let token = Cancellation()
      stops[id] = token
      active.insert(id)
      let submittedDraft = drafts[oldKey]
      let editAtSubmission = draftEdits[id, default: 0]
      if retry == nil { drafts[oldKey] = "" }
      selected = id
      reload()
      Task {
        do {
          _ = try await readySettings(c.agent)
          let broker = approvals
          let result = try await Task.detached(priority: .userInitiated) {
            try db.send(
              id, question: question, allowWrite: writable, cancellation: token, approvals: broker,
              retryOf: retry?.id)
          }.value
          if result.status == "failed" { error = result.detail }
        } catch {
          self.error = error.localizedDescription
          if retry == nil, draftEdits[id, default: 0] == editAtSubmission,
            drafts[id, default: ""].isEmpty
          {
            drafts[id] = submittedDraft
          }
        }
        active.remove(id)
        stops[id] = nil
        reload()
      }
    } catch { self.error = error.localizedDescription }
  }
}
