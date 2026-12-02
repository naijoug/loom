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
  @Published var agent = Agent.codex
  @Published var model = ""
  @Published var drafts = [String: String]()
  @Published var error: String?
  @Published var active = Set<String>()
  @Published var writeAccess = false
  var db: Store?
  private var stops = [String: Cancellation]()
  private var timer: Timer?
  private var revision = ""
  var item: Conversation? { items.first { $0.id == selected } }
  var draftKey: String { selected ?? "new-" + kind.rawValue }
  var draft: String {
    get { drafts[draftKey, default: ""] }
    set { drafts[draftKey] = newValue }
  }
  init() {
    do {
      db = try Store()
      reload()
    } catch { self.error = error.localizedDescription }
    timer = .scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.refreshIfChanged() }
    }
  }
  func refreshIfChanged() {
    guard let db, (try? db.revision()) != revision else { return }
    reload()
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
  func stop() { if let selected { stops[selected]?.cancel() } }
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
      drafts[oldKey] = ""
      selected = id
      reload()
      Task {
        do {
          let result = try await Task.detached(priority: .userInitiated) {
            try db.send(
              id, question: question, allowWrite: writable, cancellation: token, retryOf: retry?.id)
          }.value
          if result.status == "failed" { error = result.detail }
        } catch {
          self.error = error.localizedDescription
          drafts[id] = question
        }
        active.remove(id)
        stops[id] = nil
        reload()
      }
    } catch { self.error = error.localizedDescription }
  }
}
