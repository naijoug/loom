import AppKit
import LoomCore
import SwiftUI

/// Projects: the selected project's name and path, adding a folder, opening research
/// citation sources, and the @-reference file index.

extension Workspace {
  /// The project of the open or new conversation; a worktree goes by its parent's name here.
  var projectName: String? { parentProject(currentProject)?.name }
  var currentProject: String? { item.map(\.project) ?? project }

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

  /// Projects the user can pick: bot workspaces are not among them.
  var userProjects: [Project] {
    let bots = botProjectPaths
    return projects.filter { !bots.contains($0.path) }
  }

  /// The project of the latest chat, else the first one.
  var defaultProject: String? {
    let known = userProjects.filter { $0.worktree?.removed != true }
    let latest = items.filter { c in known.contains { $0.id == c.project } }
      .max { ($0.updated ?? 0) < ($1.updated ?? 0) }
    return latest?.project ?? known.first?.id
  }

  func addProject() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.prompt = "打开项目"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let added = try db?.register(url.path).id
      reload()
      chooseProject(added)
      refreshHeads()
    } catch { self.error = error.localizedDescription }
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
}
