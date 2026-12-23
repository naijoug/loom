import XCTest

@testable import LoomCore

/// The task list, how a task follows its conversations, and reading a project's plan documents.
final class PlanTaskTests: XCTestCase {
  private var base: URL!
  private var db: Store!
  private var project = ""

  override func setUpWithError() throws {
    base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(
      at: base.appendingPathComponent("project"), withIntermediateDirectories: true)
    base = base.resolvingSymlinksInPath()
    db = try Store(root: base.appendingPathComponent("data"), databaseName: "runtime.sqlite")
    project = try db.register(base.appendingPathComponent("project").path).id
  }
  override func tearDown() { try? FileManager.default.removeItem(at: base) }

  private func turn(_ conversation: String, _ status: String) throws {
    let id = UUID().uuidString
    try db.rows(
      "INSERT INTO turns(id,conversation,request,question,status) VALUES(?,?,?,'q',?)", [id, conversation, id, status])
  }

  func testAddEditOrderAndDelete() throws {
    let first = try db.addTask("  修好\n登录 ", note: " 细节 ", project: project)
    XCTAssertEqual(first.title, "修好 登录")
    XCTAssertEqual(first.note, "细节")
    XCTAssertEqual(first.stage, .todo)
    let second = try db.addTask("第二件", source: "library:x#A1", sourceTitle: "Worktree 隔离")
    XCTAssertEqual(try db.tasks().map(\.id), [first.id, second.id])
    try db.updateTask(second.id, PlanTaskChange(first: true))
    XCTAssertEqual(try db.tasks().map(\.id), [second.id, first.id])

    let edited = try db.updateTask(first.id, PlanTaskChange(title: "登录", project: "", stage: .done))
    XCTAssertEqual(edited.title, "登录")
    XCTAssertEqual(edited.note, "细节")
    XCTAssertNil(edited.project)
    XCTAssertEqual(edited.stage, .done)
    XCTAssertThrowsError(try db.updateTask(first.id, PlanTaskChange(title: " \n ")))
    XCTAssertThrowsError(try db.addTask("x", project: "missing"))
    XCTAssertThrowsError(try db.addTask(String(repeating: "长", count: 201)))

    try db.deleteTask(first.id)
    XCTAssertEqual(try db.tasks().map(\.id), [second.id])
    XCTAssertThrowsError(try db.deleteTask(first.id))
  }

  func testTaskFollowsItsConversations() throws {
    let task = try db.addTask("做", project: project)
    let a = try db.create(.chat, project: project, agent: .codex)
    XCTAssertEqual(try db.linkTask(task.id, conversation: a.id).stage, .doing)
    try turn(a.id, "completed")
    XCTAssertEqual(try db.task(task.id).stage, .review)
    let b = try db.create(.chat, project: project, agent: .codex)
    XCTAssertEqual(try db.linkTask(task.id, conversation: b.id).conversations, [b.id, a.id])
    try turn(b.id, "running")
    XCTAssertEqual(try db.task(task.id).stage, .doing, "one conversation is still running")

    try db.updateTask(task.id, PlanTaskChange(stage: .done))
    XCTAssertEqual(try db.task(task.id).stage, .done, "only the user finishes a task")
    // A conversation moves with its newest task, and deleting it leaves the task.
    let other = try db.addTask("别的")
    try db.linkTask(other.id, conversation: a.id)
    XCTAssertEqual(try db.task(task.id).conversations, [b.id])
    try db.delete(conversation: a.id)()
    XCTAssertEqual(try db.task(other.id).conversations, [])
    XCTAssertEqual(try db.task(other.id).stage, .doing)
    try db.unlinkTask(conversation: b.id)
    XCTAssertEqual(try db.task(task.id).conversations, [])
    XCTAssertThrowsError(try db.linkTask(other.id, conversation: "missing"))
  }

  func testPlanDocuments() throws {
    let root = base.appendingPathComponent("project")
    func write(_ text: String, _ path: String) throws {
      let url = root.appendingPathComponent(path)
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try text.write(to: url, atomically: true, encoding: .utf8)
    }
    try write("# 索引", "docs/plans/README.md")
    try write("# `旧` 计划\n- [x] 一\n- [ ] **二** 件\n```\n- [ ] 代码里\n```\n1. [ ] 三", "docs/plans/2026-01-02/a.md")
    try write("没有标题", "docs/plans/2026-02-01/b.md")
    try write("# 待办", "TODO.md")
    try write("秘密", "../outside.md")
    let plans = try db.planDocuments(project)
    XCTAssertEqual(
      plans.map(\.path), ["TODO.md", "docs/plans/README.md", "docs/plans/2026-02-01/b.md", "docs/plans/2026-01-02/a.md"])
    XCTAssertEqual(plans.map(\.title), ["待办", "索引", "b", "旧 计划"])
    XCTAssertEqual(plans.last?.done, 1)
    XCTAssertEqual(plans.last?.total, 3)
    let text = try db.planDocument(project, path: "docs/plans/2026-01-02/a.md")
    XCTAssertEqual(PlanDocument.openItems(text), ["二 件", "三"])
    XCTAssertThrowsError(try db.planDocument(project, path: "../outside.md"))
    XCTAssertThrowsError(try db.planDocument(project, path: "Package.swift"))
  }
}
