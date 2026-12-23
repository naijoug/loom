import LoomCore
import SwiftUI

/// One task: its mark finishes it, a click opens its details for editing in place.
struct TaskRow: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var model: PlanModel
  let task: PlanTask
  @State private var hovering = false
  @State private var deleting = false

  private var open: Bool { model.open == task.id }
  private var latest: String? { task.conversations.first { workspace.statuses[$0] != nil } }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      header
      if open { TaskDetail(workspace: workspace, model: model, task: task) }
    }
    .background(hovering && !open ? Palette.hover : .clear)
    .onHover { hovering = $0 }
    .contextMenu { menu }
    .confirmationDialog("删除任务「\(task.title)」？", isPresented: $deleting) {
      Button("删除", role: .destructive) { workspace.deleteTask(task.id) }
      Button("取消", role: .cancel) {}
    } message: { Text("任务的标题和说明会删除，它的对话保留。") }
  }

  private var header: some View {
    HStack(spacing: 10) {
      Button { finish(task.stage != .done) } label: { StageMark(stage: task.stage, size: 15).frame(width: 18, height: 22) }
        .buttonStyle(.plain)
        .help(task.stage == .done ? "重新打开" : "标为完成")
        .accessibilityLabel(task.stage == .done ? "重新打开" : "标为完成")
        .accessibilityIdentifier("task-finish")
      // Open, the title itself is the field that edits it.
      if open { TaskTitle(workspace: workspace, task: task) } else { summary }
      if let latest, let status = workspace.statuses[latest] {
        AttentionIndicator(attention: status.attention)
      }
      primary
      Menu { menu } label: { Image(systemName: "ellipsis") }
        .menuStyle(.button).buttonStyle(IconButtonStyle(size: 24)).menuIndicator(.hidden).fixedSize()
        .opacity(hovering || open ? 1 : 0.35)
        .accessibilityLabel("管理任务").accessibilityIdentifier("task-menu")
    }
    .padding(.leading, 14).padding(.trailing, 8)
    .frame(minHeight: 48)
  }

  private var summary: some View {
    Button { withAnimation(.snappy(duration: 0.2)) { model.open = task.id } } label: {
      VStack(alignment: .leading, spacing: 3) {
        Text(task.title).font(Typo.uiMedium).lineLimit(1)
          .foregroundStyle(task.stage == .done ? Palette.text2 : Palette.text)
          .strikethrough(task.stage == .done, color: Palette.text3)
        if !detail.isEmpty {
          Text(detail).font(Typo.caption).foregroundStyle(Palette.text3).lineLimit(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("task-row")
  }

  private var detail: String {
    [
      model.project == nil ? workspace.project(task.project)?.name : nil,
      task.conversations.isEmpty ? nil : "\(task.conversations.count) 个对话",
      task.note.split(separator: "\n").first.map(String.init) ?? task.sourceTitle,
    ].compactMap { $0 }.joined(separator: " · ")
  }

  /// The next thing to do with it.
  @ViewBuilder private var primary: some View {
    if let latest {
      Button("打开对话") { workspace.openConversation(latest) }
        .buttonStyle(.loom(task.stage == .review ? .primary : .secondary, small: true))
        .accessibilityIdentifier("task-open")
    } else if task.stage != .done {
      Button("开始") { workspace.startTask(task) }
        .buttonStyle(.loom(small: true)).help("开一个新对话，把任务写进输入框")
        .accessibilityIdentifier("task-start")
    }
  }

  @ViewBuilder private var menu: some View {
    if task.stage != .done, !task.conversations.isEmpty { Button("再开一个对话") { workspace.startTask(task) } }
    Button(task.stage == .done ? "重新打开" : "标为完成") { finish(task.stage != .done) }
    if [.todo, .doing].contains(task.stage) {
      Button("移到最前") { workspace.updateTask(task.id, PlanTaskChange(first: true)) }
    }
    if task.source != nil { Button("查看来源") { workspace.openTaskSource(task) } }
    Divider()
    Button("删除…", role: .destructive) { deleting = true }
  }

  private func finish(_ done: Bool) {
    withAnimation(.snappy(duration: 0.2)) {
      if done, open { model.open = nil }
      workspace.updateTask(task.id, PlanTaskChange(stage: done ? .done : task.conversations.isEmpty ? .todo : .doing))
    }
  }
}

private struct TaskTitle: View {
  @ObservedObject var workspace: Workspace
  let task: PlanTask
  @State private var title = ""
  @FocusState private var focused: Bool
  var body: some View {
    TextField("标题", text: $title, axis: .vertical)
      .textFieldStyle(.plain).font(Typo.uiMedium).lineLimit(1...4)
      .focused($focused)
      .onSubmit { focused = false }
      // A pasted line break would otherwise stay in the one-line title.
      .onChange(of: title) { _, text in if text.contains(where: \.isNewline) { title = text.split(whereSeparator: \.isNewline).joined(separator: " ") } }
      .padding(.vertical, 6)
      .frame(maxWidth: .infinity, alignment: .leading)
      .onAppear { title = task.title }
      .onChange(of: focused) { _, now in if !now { save() } }
      .onChange(of: task.title) { _, next in if !focused { title = next } }
      .onDisappear(perform: save)
      .accessibilityIdentifier("task-title")
  }
  private func save() {
    let next = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if next.isEmpty { title = task.title; return }
    // Deleting the task also closes this view.
    if next != task.title, workspace.task(task.id) != nil { workspace.updateTask(task.id, PlanTaskChange(title: next)) }
  }
}

/// The open task: its note to edit, project, conversations and origin.
private struct TaskDetail: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var model: PlanModel
  let task: PlanTask
  @State private var note = ""
  @FocusState private var focused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      TextField("说明：目标、范围、怎样算完成。开始时会一起写进输入框。", text: $note, axis: .vertical)
        .textFieldStyle(.plain).font(Typo.ui).lineSpacing(3).lineLimit(3...14)
        .focused($focused)
        .padding(10)
        .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
        .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Palette.line, lineWidth: 1))
        .accessibilityIdentifier("task-note")
      if !task.conversations.isEmpty { conversations }
      HStack(spacing: 8) {
        Menu {
          Button("无项目") { move(nil) }
          Divider()
          ForEach(workspace.parentProjects) { project in Button(project.name) { move(project.id) } }
        } label: { Label(workspace.project(task.project)?.name ?? "无项目", systemImage: "folder") }
          .menuStyle(.button).buttonStyle(.loom(.ghost, small: true)).fixedSize()
          .accessibilityIdentifier("task-project")
        if let source = task.sourceTitle {
          Button { workspace.openTaskSource(task) } label: { Label(source, systemImage: "arrow.turn.up.left").lineLimit(1) }
            .buttonStyle(.loom(.ghost, small: true)).help("查看来源").accessibilityIdentifier("task-source")
        }
        Spacer(minLength: 0)
        Button("收起") { withAnimation(.snappy(duration: 0.2)) { model.open = nil } }
          .buttonStyle(.loom(.ghost, small: true)).keyboardShortcut(.cancelAction)
      }
    }
    .padding(.leading, 42).padding(.trailing, 14).padding(.bottom, 14)
    .onAppear { note = task.note }
    .onChange(of: focused) { _, now in if !now { save() } }
    // Changed elsewhere, e.g. by an Agent with `loom task edit`, while not being edited here.
    .onChange(of: task.note) { _, next in if !focused { note = next } }
    .onDisappear(perform: save)
  }

  private var conversations: some View {
    VStack(alignment: .leading, spacing: 2) {
      ForEach(task.conversations, id: \.self) { id in
        if let status = workspace.statuses[id] {
          Button { workspace.openConversation(id) } label: {
            HStack(spacing: 8) {
              Image(systemName: status.kind == .chat ? "bubble.left" : "doc.text.magnifyingglass")
                .font(.system(size: 11)).foregroundStyle(Palette.text3).frame(width: 14)
              Text(status.title.nilIfEmpty ?? "未命名").lineLimit(1)
              Spacer(minLength: 8)
              AttentionIndicator(attention: status.attention)
              Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(Palette.text3)
            }
          }
          .buttonStyle(RowButtonStyle())
        }
      }
    }
    .padding(.horizontal, -8)
  }

  private func save() {
    guard note.trimmingCharacters(in: .whitespacesAndNewlines) != task.note, workspace.task(task.id) != nil else { return }
    workspace.updateTask(task.id, PlanTaskChange(note: note))
  }
  private func move(_ project: String?) { workspace.updateTask(task.id, PlanTaskChange(project: project ?? "")) }
}
