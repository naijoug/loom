import Foundation
import LoomCore

// `loom task …` and `loom plan …`: the user's task list and a project's plan documents. Agents can
// use them too, to note follow-up work without leaving the conversation.

extension CLI {
  func taskCommand() throws -> Int32? {
    guard let group = w.first, w.count >= 2 else { return nil }
    if group == "plan" { return try planCommand() }
    guard group == "task" else { return nil }
    switch (w[1], w.count) {
    case ("list", 2):
      var tasks = try db.tasks()
      if let project = try projectOption() { tasks = tasks.filter { $0.project == project } }
      if !a.flags.contains("--all") { tasks = tasks.filter { $0.stage != .done } }
      if machine { writeLine(try json(tasks)); return 0 }
      let names = Dictionary(uniqueKeysWithValues: try db.projects().map { ($0.id, URL(fileURLWithPath: $0.path).lastPathComponent) })
      for stage in [PlanTask.Stage.doing, .review, .todo, .done] {
        let group = tasks.filter { $0.stage == stage }
        if group.isEmpty { continue }
        writeLine(stage.rawValue)
        for task in group {
          let place = task.project.flatMap { names[$0] }.map { "  [\($0)]" } ?? ""
          writeLine("  \(task.id.prefix(8))  \(task.title)\(place)")
        }
      }
      if tasks.isEmpty { writeLine("No tasks. Add one: loom task add TITLE…") }
      return 0
    case ("add", 3...):
      let project = try projectOption() ?? (try? currentProject())
      let task = try db.addTask(
        w.dropFirst(2).joined(separator: " "), note: a.options["--note"] ?? "", project: project, request: mutationID)
      writeLine(machine ? try json(task) : task.id)
      return 0
    case ("show", 3):
      let task = try find(w[2])
      if machine { writeLine(try json(task)); return 0 }
      writeLine("\(task.title)\n\(task.id)  \(task.stage.rawValue)")
      if !task.note.isEmpty { writeLine("\n" + task.note) }
      if let source = task.sourceTitle { writeLine("\nFrom: " + source) }
      for id in task.conversations { writeLine("Chat: " + id) }
      return 0
    case ("start", 3): return try startTask(find(w[2]))
    case ("edit", 3...):
      let title = w.count > 3 ? w.dropFirst(3).joined(separator: " ") : nil
      guard title != nil || a.options["--note"] != nil || a.options["--project"] != nil else {
        throw Usage("Pass a new TITLE, --note TEXT or --project ID")
      }
      return try report(
        db.updateTask(
          find(w[2]).id, PlanTaskChange(title: title, note: a.options["--note"], project: a.options["--project"] == "" ? "" : projectOption())))
    case ("done", 3): return try report(db.updateTask(find(w[2]).id, PlanTaskChange(stage: .done)))
    case ("todo", 3): return try report(db.updateTask(find(w[2]).id, PlanTaskChange(stage: .todo)))
    case ("first", 3): return try report(db.updateTask(find(w[2]).id, PlanTaskChange(first: true)))
    case ("link", 4): return try report(db.linkTask(find(w[2]).id, conversation: w[3]))
    case ("remove", 3):
      let task = try find(w[2])
      try db.deleteTask(task.id)
      writeLine("Removed: " + task.title)
      return 0
    default: return nil
    }
  }

  private func startTask(_ task: PlanTask) throws -> Int32 {
    guard task.stage != .done else { throw LoomError("Task is already done") }
    let seconds = try a.timeLimit()
    let access = try accessMode(a, default: .ask)
    let project = try task.project ?? currentProject()
    let agent = try newConversationAgent(for: .chat)
    guard agent.supports(access) else {
      throw Usage("\(agent.name) does not support --access \(access.rawValue)")
    }
    let question = task.note.isEmpty ? task.title : task.title + "\n\n" + task.note
    guard question.utf8.count <= 65536 else { throw Usage("Task title and note exceed 65536 bytes") }

    let chat = try db.create(
      .chat, project: project, agent: agent, model: a.options["--model"], request: mutationID)
    try db.linkTask(task.id, conversation: chat.id)
    if !machine { writeLine("[chat] \(chat.id)", to: .standardError) }
    return try streamTurn(
      chat, question: question, request: mutationID, seconds: seconds, access: access, retryOf: nil)
  }

  private func planCommand() throws -> Int32? {
    switch (w[1], w.count) {
    case ("list", 2):
      let plans = try db.planDocuments(currentProject())
      if machine { writeLine(try json(plans)); return 0 }
      for plan in plans {
        writeLine("\(plan.path)  \(plan.title)" + (plan.total > 0 ? "  \(plan.done)/\(plan.total)" : ""))
      }
      if plans.isEmpty { writeLine("No plan documents. Loom reads docs/plans/**/*.md and TODO.md.") }
      return 0
    case ("show", 3):
      writeLine(try db.planDocument(currentProject(), path: w[2]))
      return 0
    default: return nil
    }
  }

  private func report(_ task: PlanTask) throws -> Int32 {
    writeLine(machine ? try json(task) : "\(task.stage.rawValue)  \(task.title)")
    return 0
  }

  /// A task by ID, or by the first characters `task list` prints.
  private func find(_ key: String) throws -> PlanTask {
    let matches = try db.tasks().filter { $0.id.lowercased().hasPrefix(key.lowercased()) }
    guard key.count >= 4, matches.count == 1 else {
      throw LoomError(matches.count > 1 ? "Several tasks match \(key); use more of the ID" : "No task matches " + key)
    }
    return matches[0]
  }
}
