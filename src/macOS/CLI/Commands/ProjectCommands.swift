import Darwin
import Foundation
import LoomCore

// `loom project …`: registered folders, their uncommitted changes, commits and checks.

extension CLI {
  func projectCommand() throws -> Int32? {
    guard w.first == "project", w.count >= 2 else { return nil }
    if w == ["project", "list"] {
      let list = try db.projects()
      writeLine(
        machine ? try json(list) : list.map { "\($0.id)  \($0.path)" }.joined(separator: "\n"))
      return 0
    }
    if w.count == 3 && w[1] == "add" {
      let p = try db.register(w[2], request: mutationID)
      writeLine(machine ? try json(p) : p.id)
      return 0
    }
    switch w[1] {
    case "changes" where w.count == 2: return try projectChanges()
    case "commit": return try projectCommit(Array(w.dropFirst(2)))
    case "checks": return try projectChecks(Array(w.dropFirst(2)))
    case "check" where w.count == 2: return try runProjectChecks()
    default: return nil
    }
  }

  /// `--project` as an ID, a path or the name of a registered project's folder.
  func projectOption() throws -> String? {
    guard let given = a.options["--project"] else { return nil }
    let projects = try db.projects()
    if let match = projects.first(where: { $0.id == given }) { return match.id }
    let path = URL(fileURLWithPath: (given as NSString).expandingTildeInPath)
      .standardizedFileURL.resolvingSymlinksInPath().path
    if let match = projects.first(where: { $0.path == path }) { return match.id }
    let named = projects.filter { URL(fileURLWithPath: $0.path).lastPathComponent.lowercased() == given.lowercased() }
    if named.count == 1 { return named[0].id }
    throw LoomError(
      named.isEmpty
        ? "No project matches \(given). List them with: loom project list"
        : "Several projects are named \(given); pass the ID from: loom project list")
  }

  /// `--project`, or the registered project that contains the current directory.
  func currentProject() throws -> String {
    if let id = try projectOption() { return id }
    let here = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
      .standardizedFileURL.resolvingSymlinksInPath().path
    let match = try db.projects()
      .filter { here == $0.path || here.hasPrefix($0.path + "/") }
      .max { $0.path.count < $1.path.count }
    guard let match else {
      throw Usage("Not inside a registered project. Pass --project ID or run: loom project add .")
    }
    return match.id
  }

  private func projectChanges() throws -> Int32 {
    let changes = try db.projectChanges(currentProject(), path: a.options["--path"])
    if machine { writeLine(try json(changes)); return 0 }
    writeLine("\(changes.branch ?? "detached") · \(changes.head ?? "no commits yet") · \(changes.files.count) uncommitted")
    for file in changes.files { writeLine("  " + describe(file)) }
    if let patch = changes.patch { writeLine(patch) }
    if changes.tooLarge { writeLine("  diff too large to show") }
    return 0
  }

  func describe(_ file: FileChange) -> String {
    let counts = file.additions.map { "+\($0) −\(file.deletions ?? 0)" } ?? "binary"
    let letter = file.status == "untracked" ? "?" : file.status.prefix(1).uppercased()
    let state = file.state.flatMap { $0 == "applied" ? nil : "  (\($0))" } ?? ""
    return "\(letter)  \(file.path)  \(counts)\(state)"
  }

  private func projectCommit(_ paths: [String]) throws -> Int32 {
    guard let message = a.options["--message"] else { throw Usage("Pass --message TEXT") }
    guard paths.isEmpty == a.flags.contains("--all") else {
      throw Usage("Name the files to commit, or pass --all for every uncommitted change")
    }
    let project = try currentProject()
    let chosen = paths.isEmpty ? try db.projectChanges(project).files.map(\.path) : paths
    let commit = try db.commit(project, message: message, paths: chosen, request: mutationID)
    writeLine(machine ? try json(commit) : "\(commit.id)  \(commit.summary)")
    return 0
  }

  private func projectChecks(_ words: [String]) throws -> Int32 {
    let project = try currentProject()
    var settings = try db.checkSettings(project)
    switch words.first {
    case nil:
      if a.options["--auto"] != nil || a.options["--rounds"] != nil { break }
      if machine { writeLine(try json(settings)); return 0 }
      for (i, check) in settings.checks.enumerated() {
        writeLine("\(i + 1)  \(check.name)  \(check.command)")
      }
      if settings.checks.isEmpty { writeLine("No checks yet. Add one with: loom project checks add COMMAND") }
      writeLine("After a turn: \(settings.auto ? "run automatically, up to \(settings.rounds) fixes" : "off")")
      for s in settings.suggestions ?? [] { writeLine("Suggested: \(s.command)") }
      return 0
    case "add" where words.count >= 2:
      let command = words.dropFirst().joined(separator: " ")
      settings.checks.append(.init(name: a.options["--name"] ?? command, command: command))
    case "remove" where words.count == 2:
      guard let n = Int(words[1]), settings.checks.indices.contains(n - 1) else {
        throw Usage("Give the number shown by: loom project checks")
      }
      settings.checks.remove(at: n - 1)
    default: throw Usage("Use: loom project checks [add COMMAND | remove N] [--auto on|off] [--rounds N]")
    }
    if let auto = a.options["--auto"] {
      guard ["on", "off"].contains(auto) else { throw Usage("--auto is on or off") }
      settings.auto = auto == "on"
    }
    if let raw = a.options["--rounds"] {
      guard let rounds = Int(raw), (1...ProjectCheckRules.maximumRounds).contains(rounds) else {
        throw Usage("--rounds is 1–\(ProjectCheckRules.maximumRounds)")
      }
      settings.rounds = rounds
    }
    guard !settings.auto || !settings.checks.isEmpty else { throw Usage("Add a check first") }
    let saved = try db.saveCheckSettings(project, settings)
    if machine { writeLine(try json(saved)) }
    return 0
  }

  /// Runs the checks and follows them. Exits 0 when all pass, 1 on a failure, 130 when stopped.
  private func runProjectChecks() throws -> Int32 {
    let interrupted = DispatchSemaphore(value: 0)
    signal(SIGINT, SIG_IGN)
    let interrupt = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
    interrupt.setEventHandler { interrupted.signal() }
    interrupt.resume()
    defer { interrupt.cancel() }
    var run = try db.startChecks(project: currentProject(), request: mutationID)
    var shown = 0
    while true {
      while shown < run.steps.count, !["waiting", "running"].contains(run.steps[shown].state) {
        let step = run.steps[shown]
        shown += 1
        guard !machine else { continue }
        let time = step.seconds.map { String(format: "  %.1f s", $0) } ?? ""
        writeLine("\(step.state)  \(step.name)\(time)")
        if ["failed", "timedOut"].contains(step.state) { writeLine(step.output) }
      }
      guard run.state == "running" else { break }
      if interrupted.wait(timeout: .now() + 0.2) == .success { try db.stopChecks(run.id) }
      run = try db.checkRun(run.id)
    }
    if machine { writeLine(try json(run)) }
    return run.state == "passed" ? 0 : run.state == "stopped" ? 130 : 1
  }

  /// `loom chat revert ID [--turn TURN] [--path FILE] [--redo] --yes`; lists the files without `--yes`.
  func revertTurn(_ conversation: Conversation) throws -> Int32 {
    let turns = try db.history(conversation.id).filter { ($0.changes?.files ?? 0) > 0 }
    guard let turn = a.options["--turn"].map({ id in turns.first { $0.id == id } }) ?? turns.last else {
      throw LoomError("No changes recorded for that turn")
    }
    let redo = a.flags.contains("--redo")
    guard a.flags.contains("--yes") else {
      let changes = try db.changes(turn.id, states: true)
      if machine { writeLine(try json(changes)); return 0 }
      writeLine(turn.id)
      for file in changes.files { writeLine("  " + describe(file)) }
      writeLine("Pass --yes to \(redo ? "redo" : "undo") these files. Files edited since are left alone.")
      return 0
    }
    let result = try db.revert(
      turn.id, paths: a.options["--path"].map { [$0] }, redo: redo, request: mutationID)
    if machine {
      writeLine(try json(result))
    } else {
      for path in result.restored { writeLine("\(redo ? "redone" : "undone")  \(path)") }
      for c in result.conflicts { writeLine("kept  \(c.path)  \(c.reason)") }
      if result.restored.isEmpty && result.conflicts.isEmpty { writeLine("Nothing to do") }
    }
    return result.conflicts.isEmpty ? 0 : 1
  }
}
