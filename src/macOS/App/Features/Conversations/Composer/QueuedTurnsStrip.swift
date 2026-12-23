import LoomCore
import SwiftUI

/// Strip above the composer listing next-turn messages queued in loomd: edit, cancel, resume.

/// Daemon-hosted next-turn queue strip rendered above the composer.
struct QueuedTurnsStrip: View {
  @ObservedObject var workspace: Workspace
  let running: Bool
  @State private var editingID: String?
  @State private var editText = ""

  private var hasPaused: Bool {
    workspace.queuedTurns.contains { $0.state == .paused }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        Label("待发队列 · \(workspace.queuedTurns.count)", systemImage: "list.bullet.indent")
          .font(Typo.caption.weight(.semibold))
          .foregroundStyle(Palette.text2)
        if hasPaused {
          Text("已暂停")
            .font(Typo.caption.weight(.medium))
            .foregroundStyle(Palette.warning)
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(Palette.warning.opacity(0.12), in: Capsule())
        }
        Spacer(minLength: 8)
        if hasPaused && !running {
          Button("继续队列") { workspace.resumeQueue() }
            .buttonStyle(.loom(.primary, small: true))
            .accessibilityIdentifier("queue-resume")
        }
      }
      ForEach(Array(workspace.queuedTurns.enumerated()), id: \.element.id) { index, item in
        row(index: index, item: item)
      }
    }
    .padding(10)
    .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.line, lineWidth: 1))
    .accessibilityIdentifier("queued-turns-strip")
  }

  @ViewBuilder private func row(index: Int, item: QueuedTurn) -> some View {
    let busy = item.state == .dispatching
    VStack(alignment: .leading, spacing: 6) {
      if editingID == item.id {
        HStack(spacing: 6) {
          TextField("编辑待发消息", text: $editText)
            .textFieldStyle(.loom)
            .onSubmit { saveEdit(item) }
            .accessibilityIdentifier("queue-edit-field")
          Button("保存") { saveEdit(item) }
            .buttonStyle(.loom(.primary, small: true))
            .disabled(editText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("queue-edit-save")
          Button("取消") { editingID = nil }
            .buttonStyle(.loom(.ghost, small: true))
        }
      } else {
        HStack(alignment: .top, spacing: 8) {
          Text("\(index + 1).")
            .font(Typo.monoSmall.weight(.semibold))
            .foregroundStyle(Palette.text3)
            .frame(width: 18, alignment: .trailing)
          VStack(alignment: .leading, spacing: 3) {
            Text(workspace.kind == .research ? ResearchBrief.parse(item.question).question : item.question)
              .font(Typo.ui)
              .foregroundStyle(Palette.text)
              .lineLimit(3)
              .textSelection(.enabled)
            HStack(spacing: 6) {
              if item.access != .read {
                MetaChip(text: item.access.title, symbol: item.access.symbol)
              }
              if item.modelSpecified {
                MetaChip(text: item.nextModel ?? "默认模型", symbol: "cpu")
              }
              if busy {
                Text("正在发送…").font(Typo.caption).foregroundStyle(Palette.accent)
              } else if let notice = item.notice, !notice.isEmpty {
                Text(notice).font(Typo.caption).foregroundStyle(Palette.warning).lineLimit(2)
              }
            }
          }
          Spacer(minLength: 4)
          HStack(spacing: 4) {
            Button {
              editingID = item.id
              editText = item.question
            } label: {
              Image(systemName: "pencil")
            }
            .buttonStyle(IconButtonStyle(size: 22))
            .help("编辑")
            .accessibilityLabel("编辑排队消息")
            .accessibilityIdentifier("queue-edit-\(item.id)")
            .disabled(busy)

            Button {
              workspace.cancelQueuedTurn(item, recallToDraft: true)
            } label: {
              Image(systemName: "arrow.uturn.down")
            }
            .buttonStyle(IconButtonStyle(size: 22))
            .help("取回草稿")
            .accessibilityLabel("取回排队消息到输入框")
            .accessibilityIdentifier("queue-recall-\(item.id)")
            .disabled(busy)

            Button {
              workspace.cancelQueuedTurn(item, recallToDraft: false)
            } label: {
              Image(systemName: "xmark")
            }
            .buttonStyle(IconButtonStyle(size: 22))
            .help("移除")
            .accessibilityLabel("移除排队消息")
            .accessibilityIdentifier("queue-cancel-\(item.id)")
            .disabled(busy)
          }
        }
      }
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .background(Palette.surface, in: RoundedRectangle(cornerRadius: Theme.corner))
    .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Palette.line, lineWidth: 1))
  }

  private func saveEdit(_ item: QueuedTurn) {
    let trimmed = editText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    workspace.updateQueuedTurn(item, question: trimmed)
    editingID = nil
  }
}
