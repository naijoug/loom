import LoomCore
import SwiftUI

/// Pieces that show a task outside the plan page: its stage mark, the chip in a conversation's
/// header, the banner over a new conversation and the menu that puts a conversation in a task.

extension PlanTask.Stage {
  var title: String {
    switch self {
    case .todo: "待办"
    case .doing: "进行中"
    case .review: "待检查"
    case .done: "完成"
    }
  }
  var symbol: String {
    switch self {
    case .todo: "circle"
    case .doing: "circle.lefthalf.filled"
    case .review: "eye.circle.fill"
    case .done: "checkmark.circle.fill"
    }
  }
  @MainActor var tint: Color {
    switch self {
    case .todo: Palette.text3
    case .doing: Palette.accent
    case .review: Palette.warning
    case .done: Palette.success
    }
  }
}

struct StageMark: View {
  let stage: PlanTask.Stage
  var size: CGFloat = 14
  var body: some View {
    Image(systemName: stage.symbol)
      .font(.system(size: size, weight: .medium))
      .foregroundStyle(stage.tint)
      .accessibilityLabel(stage.title)
  }
}

/// The task a conversation works on, in its header.
struct TaskChip: View {
  @ObservedObject var workspace: Workspace
  let task: PlanTask
  let conversation: String
  private var sameTitle: Bool {
    guard let title = workspace.item?.title, !title.isEmpty else { return false }
    return task.title.hasPrefix(title) || title.hasPrefix(task.title)
  }
  var body: some View {
    Menu {
      Section(task.stage.title + "：" + task.title) {
        if task.stage == .done {
          Button("重新打开") { workspace.updateTask(task.id, PlanTaskChange(stage: .doing)) }
        } else {
          Button("标为完成") { workspace.updateTask(task.id, PlanTaskChange(stage: .done)) }
        }
        Button("在计划中查看") { workspace.showTask(task.id) }
      }
      Divider()
      Button("移出这个任务") { workspace.unlinkTask(conversation: conversation) }
    } label: {
      HStack(spacing: 4) {
        StageMark(stage: task.stage, size: 10)
        // A conversation started from a task usually has its title already.
        Text(sameTitle ? "任务\(task.stage.title)" : task.title).lineLimit(1)
      }
      .font(Typo.caption)
      .foregroundStyle(Palette.text2)
      .padding(.horizontal, 7)
      .frame(maxWidth: 180)
      .frame(height: 20)
      .background(Palette.text2.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
      .contentShape(Rectangle())
      .accessibilityElement(children: .combine)
    }
    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
    .fixedSize()
    .help("任务：" + task.title)
    .accessibilityLabel("任务 \(task.title)，\(task.stage.title)")
    .accessibilityIdentifier("task-chip")
  }
}

/// Says which task the conversation being written belongs to.
struct TaskDraftBanner: View {
  @ObservedObject var workspace: Workspace
  let task: PlanTask
  var body: some View {
    HStack(spacing: 7) {
      Image(systemName: "checklist").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.accent)
      Text("任务").foregroundStyle(Palette.text3)
      Text(task.title).foregroundStyle(Palette.text).lineLimit(1)
      Spacer(minLength: 8)
      Text("发送后自动关联").foregroundStyle(Palette.text3).lineLimit(1)
      Button { workspace.taskDrafts[workspace.draftKey] = nil } label: { Image(systemName: "xmark") }
        .buttonStyle(IconButtonStyle(size: 20))
        .help("不关联任务").accessibilityLabel("不关联任务").accessibilityIdentifier("task-draft-remove")
    }
    .font(Typo.caption)
    .padding(.leading, 12).padding(.trailing, 6)
    .frame(height: 30)
    .background(Palette.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: Theme.corner))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("task-draft")
  }
}

/// Puts an existing conversation in a task.
struct TaskLinkMenu: View {
  @ObservedObject var workspace: Workspace
  let item: Conversation
  var body: some View {
    let project = workspace.parentProject(item.project)?.id
    let open = workspace.tasks.filter { $0.stage != .done && ($0.project == nil || $0.project == project) }
    Menu {
      ForEach(open.prefix(12)) { task in
        Button(task.title) { workspace.linkTask(task.id, conversation: item.id) }
      }
      if !open.isEmpty { Divider() }
      Button("用标题新建任务") {
        if let made = workspace.addTask(item.title.nilIfEmpty ?? "未命名", project: project) {
          workspace.linkTask(made.id, conversation: item.id)
        }
      }
    } label: { Label("加入任务", systemImage: "checklist") }
  }
}
