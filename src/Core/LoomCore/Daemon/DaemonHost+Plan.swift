import Foundation

/// loomd's `task.*` and `plan.*` methods and their client side.
extension DaemonHost {
  func dispatchPlanRead(_ method: String, _ p: Fields) throws -> Any? {
    switch method {
    case "task.list": return try wireValue(db.tasks())
    case "plan.list": return try wireValue(db.planDocuments(p.field("project")))
    case "plan.read": return try db.planDocument(p.field("project"), path: p.field("path"))
    default: return nil
    }
  }

  /// Runs inside the command lock and its transaction.
  func dispatchTaskWrite(_ method: String, _ p: Fields) throws -> Any? {
    switch method {
    case "task.add":
      return try wireValue(
        db.addTask(
          p.field("title"), note: p["note"] ?? "", project: p["project"], source: p["source"],
          sourceTitle: p["sourceTitle"]))
    case "task.update":
      let stage = try p["stage"].map { raw in
        guard let stage = PlanTask.Stage(rawValue: raw) else { throw LoomError("Unknown task stage") }
        return stage
      }
      return try wireValue(
        db.updateTask(
          p.field("id"),
          PlanTaskChange(
            title: p["title"], note: p["note"], project: p["project"], stage: stage, first: p["first"] == "1")))
    case "task.link": return try wireValue(db.linkTask(p.field("id"), conversation: p.field("conversation")))
    case "task.unlink":
      try db.unlinkTask(conversation: p.field("conversation"))
      return true
    case "task.delete":
      try db.deleteTask(p.field("id"))
      return true
    default: return nil
    }
  }
}

extension DaemonClient {
  private static let tasks: Set<String> = ["tasks"]
  /// The user's task list, in order.
  public func tasks() throws -> [PlanTask] { try rpc("task.list", [:], requiring: Self.tasks) }
  @discardableResult
  public func addTask(
    _ title: String, note: String = "", project: String? = nil, source: String? = nil, sourceTitle: String? = nil,
    request: String = UUID().uuidString
  ) throws -> PlanTask {
    var p = ["title": title, "note": note, "request": request]
    p["project"] = project
    p["source"] = source
    p["sourceTitle"] = sourceTitle
    return try rpc("task.add", p, requiring: Self.tasks)
  }
  @discardableResult
  public func updateTask(_ id: String, _ change: PlanTaskChange) throws -> PlanTask {
    var p = ["id": id, "request": UUID().uuidString]
    p["title"] = change.title
    p["note"] = change.note
    p["project"] = change.project
    p["stage"] = change.stage?.rawValue
    if change.first { p["first"] = "1" }
    return try rpc("task.update", p, requiring: Self.tasks)
  }
  @discardableResult
  public func linkTask(_ id: String, conversation: String) throws -> PlanTask {
    try rpc(
      "task.link", ["id": id, "conversation": conversation, "request": UUID().uuidString], requiring: Self.tasks)
  }
  public func unlinkTask(conversation: String) throws {
    let _: Bool = try rpc(
      "task.unlink", ["conversation": conversation, "request": UUID().uuidString], requiring: Self.tasks)
  }
  public func deleteTask(_ id: String) throws {
    let _: Bool = try rpc("task.delete", ["id": id, "request": UUID().uuidString], requiring: Self.tasks)
  }
  /// The project's plan documents.
  public func planDocuments(_ project: String) throws -> [PlanDocument] {
    try rpc("plan.list", ["project": project], requiring: Self.tasks)
  }
  public func planDocument(_ project: String, path: String) throws -> String {
    try rpc("plan.read", ["project": project, "path": path], requiring: Self.tasks)
  }
}
