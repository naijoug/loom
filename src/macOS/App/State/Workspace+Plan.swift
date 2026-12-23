import AppKit
import LoomCore

/// The user's tasks: changing them, starting a conversation for one, and going from a task to
/// where it came from.
extension Workspace {
  func refreshTasks() {
    guard tasksSupported, let db else { return }
    guard let list = try? db.tasks(), list != tasks else { return }
    tasks = list
  }

  func task(_ id: String?) -> PlanTask? { id.flatMap { id in tasks.first { $0.id == id } } }
  func task(of conversation: String) -> PlanTask? { tasks.first { $0.conversations.contains(conversation) } }

  /// Sidebar detail: what waits for the user, otherwise how much is open.
  var planDetail: String? {
    let review = tasks.filter { $0.stage == .review }.count, open = tasks.filter { $0.stage != .done }.count
    return review > 0 ? "\(review) 待检查" : open > 0 ? "\(open)" : nil
  }

  private func change(_ work: (DaemonClient) throws -> Void) {
    guard let db else { return }
    do {
      try work(db)
      refreshTasks()
    } catch { self.error = error.localizedDescription }
  }

  @discardableResult
  func addTask(
    _ title: String, note: String = "", project: String?, source: String? = nil, sourceTitle: String? = nil
  ) -> PlanTask? {
    var made: PlanTask?
    change { made = try $0.addTask(title, note: note, project: project, source: source, sourceTitle: sourceTitle) }
    return made
  }
  func updateTask(_ id: String, _ value: PlanTaskChange) { change { try $0.updateTask(id, value) } }
  func linkTask(_ id: String, conversation: String) { change { try $0.linkTask(id, conversation: conversation) } }
  func unlinkTask(conversation: String) { change { try $0.unlinkTask(conversation: conversation) } }
  func deleteTask(_ id: String) {
    change { try $0.deleteTask(id) }
    taskDrafts = taskDrafts.filter { $0.value != id }
  }

  // MARK: Working on a task

  /// The task the conversation being written will work on.
  var draftTask: PlanTask? { selected == nil && kind == .chat ? task(taskDrafts[draftKey]) : nil }

  /// A new Chat with the task written out; sending it links the conversation.
  func startTask(_ task: PlanTask) {
    guard let target = task.project ?? parentProject(project)?.id ?? defaultProject else {
      error = "先添加一个项目，再开始任务。"
      return
    }
    newConversation(in: target)
    guard taskDrafts[draftKey] != task.id else { return }
    taskDrafts[draftKey] = task.id
    insertDraft(task.note.isEmpty ? task.title : task.title + "\n\n" + task.note, append: true)
  }

  func openConversation(_ id: String) {
    guard let status = statuses[id] else { return }
    if kind != status.kind { change(status.kind) }
    select(id)
  }

  func showTask(_ id: String) {
    plan.tab = .tasks
    if let project = plan.project, task(id)?.project != project { plan.project = nil }
    if task(id)?.stage == .done { plan.showsDone = true }
    plan.open = id
    page = .plan
  }

  // MARK: Where a task comes from

  private func source(_ feature: ResearchLibrary.Feature, _ info: LibraryInfo) -> String {
    "library:\(info.id)#\(feature.id)"
  }
  func task(for feature: ResearchLibrary.Feature, in info: LibraryInfo) -> PlanTask? {
    let source = source(feature, info)
    return tasks.first { $0.source == source }
  }

  /// A task to build this feature, with how a few products do it as its note.
  func planFeature(_ feature: ResearchLibrary.Feature, in library: ResearchLibrary, _ info: LibraryInfo) {
    let examples = library.others.compactMap { product -> String? in
      guard product.status(feature.id) == .yes, let how = product.features[feature.id]?.how, !how.isEmpty else { return nil }
      let line = how.split(separator: "\n").joined(separator: "；").replacingOccurrences(of: "**", with: "")
      return "- \(product.name)：" + (line.count > 280 ? line.prefix(280) + "…" : line)
    }
    let own = library.own.map { "给 \($0.name) " } ?? ""
    let ask = own + "做这个功能：先核对现状，再按项目的习惯实现，补上测试。"
    let note = ([feature.summary, ask] + [examples.isEmpty ? nil : "同类产品的做法，供参考：\n" + examples.prefix(3).joined(separator: "\n")])
      .compactMap { $0 }.joined(separator: "\n\n")
    addTask(
      feature.title, note: note, project: parentProject(info.project ?? project)?.id, source: source(feature, info),
      sourceTitle: "资料库「\(library.title)」")
  }

  func documentSource(_ project: String, _ path: String) -> String { "doc:\(project):\(path)" }

  func openTaskSource(_ task: PlanTask) {
    guard let source = task.source else { return }
    if source.hasPrefix("library:"), let mark = source.lastIndex(of: "#") {
      page = .library
      library.show(
        id: String(source[..<mark].dropFirst(8)), conversation: nil,
        feature: String(source[source.index(after: mark)...]), db)
    } else if source.hasPrefix("doc:") {
      let parts = source.dropFirst(4).split(separator: ":", maxSplits: 1).map(String.init)
      guard parts.count == 2 else { return }
      plan.project = parts[0]
      plan.tab = .documents
      page = .plan
      plan.read(parts[1], in: parts[0], db)
    }
  }

  /// Hands a plan document to an Agent in a new Chat.
  func startDocument(_ path: String, title: String, in project: String) {
    newConversation(in: project)
    // The plan's own task, not one made from a single step of it.
    let source = documentSource(project, path)
    if let task = tasks.first(where: { $0.source == source && $0.title == title && $0.stage != .done }) {
      taskDrafts[draftKey] = task.id
    }
    insertDraft("按计划「\(title)」继续实现：@\(path)\n先核对代码里已经完成的部分，再做下一步，完成后更新这份计划。", append: true)
  }
}
