import AppKit
import LoomCore
import SwiftUI

/// Worktrees: which checkout and branch each project folder is on, and creating, merging,
/// removing and restoring worktrees. An older loomd hides all of it except the branch.
extension Workspace {
  /// The dialog open over the window.
  enum WorktreeDialog: Identifiable, Equatable {
    /// `starts`: begin a conversation in the new worktree.
    case create(project: String, starts: Bool)
    case manage(project: String)
    var id: String {
      switch self {
      case .create(let project, _): "create-" + project
      case .manage(let project): "manage-" + project
      }
    }
  }

  // MARK: Reading

  func project(_ id: String?) -> Project? { id.flatMap { id in projects.first { $0.id == id } } }

  /// The repository's own folder: a worktree's parent, else the project itself.
  func parentProject(_ id: String?) -> Project? {
    guard let found = project(id) else { return nil }
    return project(found.worktree?.parent) ?? found
  }

  /// Projects without their worktrees, as listed in pickers.
  var parentProjects: [Project] { userProjects.filter { $0.worktree == nil } }

  /// The worktrees of a project whose folder is there.
  func worktrees(of parent: String) -> [Project] {
    projects.filter { $0.worktree?.parent == parent && $0.worktree?.removed == false }
  }

  /// Projects, each followed by its worktrees.
  var projectTree: [Project] { parentProjects.flatMap { [$0] + worktrees(of: $0.id) } }

  /// "loom", or "loom · amber-fox" for a worktree.
  func projectLabel(_ id: String?) -> String? {
    guard let found = project(id) else { return nil }
    guard found.worktree != nil, let parent = parentProject(id) else { return found.name }
    return parent.name + " · " + found.name
  }

  func head(_ id: String?) -> GitHead? { project(id).flatMap { heads[$0.path] } }

  /// Re-reads every folder's branch; agents and terminals switch branches too. A few small
  /// files per project, off the main thread.
  func refreshHeads() {
    guard !readingHeads else { return }
    readingHeads = true
    let paths = projects.filter { $0.worktree?.removed != true }.map(\.path)
    Task {
      let read = await Task.detached(priority: .utility) {
        Dictionary(paths.compactMap { p in GitHead.read(p).map { (p, $0) } }, uniquingKeysWith: { a, _ in a })
      }.value
      readingHeads = false
      if read != heads { heads = read }
    }
  }

  // MARK: Choosing

  /// Moves a conversation that has not started to another folder, keeping what was typed.
  func chooseProject(_ id: String?) {
    let old = draftKey, text = draft
    project = id
    if selected == nil, draftKey != old, let task = taskDrafts.removeValue(forKey: old) { taskDrafts[draftKey] = task }
    guard selected == nil, draftKey != old, !text.isEmpty, draft.isEmpty else { return }
    drafts[old] = nil
    draft = text
  }

  /// A new conversation of the current kind in this folder.
  func start(in project: String) {
    self.project = project
    newAccess = .ask
    select(nil)
    focusRequest += 1
  }

  func newConversation(in project: String) {
    page = .conversations
    if kind != .chat { change(.chat) }
    start(in: project)
  }

  // MARK: Changing

  func removeWorktree(_ tree: Project, force: Bool, deleteBranch: Bool) async throws {
    let id = tree.id
    _ = try await background { try $0.removeWorktree(id, force: force, deleteBranch: deleteBranch) }
    if project == id { chooseProject(tree.worktree?.parent) }
    reload()
    refreshHeads()
  }

  func restoreWorktree(_ id: String) {
    Task {
      do {
        _ = try await background { try $0.restoreWorktree(id) }
        reload()
        refreshHeads()
      } catch { self.error = error.localizedDescription }
    }
  }

  /// A new conversation in the worktree with the conflict described, ready to send.
  func resolveConflicts(_ tree: String, _ merge: WorktreeMerge) {
    newConversation(in: tree)
    insertDraft(
      """
      当前分支合并到 \(merge.into) 时有冲突。请在当前目录把 \(merge.into) 合并进来，保留两边的意图解决冲突，\
      运行检查后提交。冲突的文件：
      \(merge.conflicts.map { "- " + $0 }.joined(separator: "\n"))
      """, append: true)
  }

  func reveal(_ path: String) {
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
  }
}

/// Short, easy to say names for worktrees nobody named.
enum WorktreeNames {
  private static let first = [
    "amber", "brisk", "calm", "cedar", "clear", "coral", "crisp", "dawn", "ember", "fern", "frost",
    "gold", "hazel", "indigo", "ivory", "jade", "lunar", "maple", "mint", "misty", "opal", "quiet",
    "rapid", "sage", "silver", "solar", "swift", "teal", "vivid", "wild",
  ]
  private static let second = [
    "badger", "bear", "crane", "deer", "dove", "eagle", "falcon", "finch", "fox", "gecko", "hare",
    "heron", "ibis", "jay", "koala", "lark", "lynx", "marten", "moth", "newt", "orca", "otter",
    "owl", "panda", "puma", "raven", "robin", "seal", "tiger", "wren",
  ]
  static func suggest(avoiding taken: Set<String>) -> String {
    for _ in 0..<50 {
      let name = first.randomElement()! + "-" + second.randomElement()!
      if !taken.contains(name) { return name }
    }
    return "worktree-" + UUID().uuidString.prefix(6).lowercased()
  }
}
