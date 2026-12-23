import Foundation
import LoomCore

// `loom worktree …`: separate checkouts of the current project, each on its own branch.

extension CLI {
  func worktreeCommand() throws -> Int32? {
    guard w.first == "worktree", w.count >= 2 else { return nil }
    let project = try currentProject()
    switch (w[1], w.count) {
    case ("list", 2):
      let all = try db.worktrees(project, details: true)
      if machine { writeLine(try json(all)); return 0 }
      for tree in all { writeLine(describe(tree)) }
      for gone in try removed(project) {
        writeLine("\(gone.name)  (removed; bring back with: loom worktree restore \(gone.name))")
      }
      return 0
    case ("new", 3):
      let name = w[2]
      let branch: WorktreeBranch = a.options["--branch"].map { .existing($0) }
        ?? .new(a.options["--new-branch"] ?? "loom/" + name, base: a.options["--base"])
      return show(try db.createWorktree(project, name: name, branch: branch, request: mutationID))
    case ("open", 3):
      let path = URL(fileURLWithPath: w[2]).standardizedFileURL.path
      return show(try db.openWorktree(project, path: path, request: mutationID))
    case ("merge", 2...3):
      let tree = try named(w.count == 3 ? w[2] : nil, in: project)
      let result = try db.mergeWorktree(tree.id, request: mutationID)
      if machine { writeLine(try json(result)); return result.conflicts.isEmpty ? 0 : 1 }
      if result.conflicts.isEmpty {
        writeLine("Merged \(result.commits) commit(s) into \(result.into)")
        return 0
      }
      writeLine("Not merged: these files conflict with \(result.into)")
      for file in result.conflicts { writeLine("  " + file) }
      writeLine("Merge \(result.into) into the worktree, resolve them there, then try again.")
      return 1
    case ("remove", 3):
      let tree = try named(w[2], in: project)
      _ = try db.removeWorktree(
        tree.id, force: a.flags.contains("--yes"), deleteBranch: a.flags.contains("--delete-branch"),
        request: mutationID)
      if !machine { writeLine("Removed \(tree.name)" + (a.flags.contains("--delete-branch") ? " and its branch" : "; its branch is kept")) }
      return 0
    case ("restore", 3):
      guard let tree = try removed(project).first(where: { $0.name == w[2] || $0.id == w[2] }) else {
        throw LoomError("No removed worktree named " + w[2])
      }
      return show(try db.restoreWorktree(tree.id, request: mutationID))
    default: return nil
    }
  }

  private func show(_ project: Project) -> Int32 {
    writeLine(machine ? (try? json(project)) ?? project.id : "\(project.id)  \(project.path)")
    return 0
  }

  private func describe(_ tree: WorktreeInfo) -> String {
    var parts = [tree.name, tree.branch ?? "detached at \(tree.head ?? "?")"]
    if tree.missing {
      parts.append("folder missing")
    } else {
      parts.append(tree.changed.map { $0 == 0 ? "clean" : "\($0) uncommitted" } ?? "?")
    }
    if let base = tree.base, let ahead = tree.ahead, let behind = tree.behind, ahead + behind > 0 {
      parts.append("+\(ahead) −\(behind) against \(base)")
    }
    if tree.project == nil { parts.append("not opened in Loom") }
    return parts.joined(separator: "  ") + "\n  " + tree.path
  }

  private func removed(_ project: String) throws -> [Project] {
    let all = try db.projects()
    let parent = all.first { $0.id == project }?.worktree?.parent ?? project
    return all.filter {
      $0.worktree?.parent == parent && $0.worktree?.removed == true && $0.worktree?.gone == false
    }
  }

  /// A worktree by name or project ID; without either, the one containing the current directory.
  private func named(_ name: String?, in project: String) throws -> Project {
    let all = try db.projects().filter { $0.worktree?.removed == false }
    guard let name else {
      guard let here = all.first(where: { $0.id == project }) else {
        throw Usage("Not inside a worktree. Name one from: loom worktree list")
      }
      return here
    }
    let parent = all.first { $0.id == project }?.worktree?.parent ?? project
    guard let tree = all.first(where: {
      $0.worktree?.parent == parent && ($0.name == name || $0.id == name)
    }) else { throw LoomError("No worktree named \(name). See: loom worktree list") }
    return tree
  }
}
