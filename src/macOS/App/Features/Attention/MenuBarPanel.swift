import AppKit
import LoomCore
import SwiftUI
import UserNotifications

/// Menu bar panel: conversations that want the user, and the approvals waiting.
struct MenuBarPanel: View {
  @ObservedObject var workspace: Workspace
  @State private var question = ""
  var body: some View {
    let waiting = workspace.needingAttention
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text("Loom").font(Typo.uiMedium)
        Spacer()
        if workspace.approvalCount > 0 {
          Text("\(workspace.approvalCount) 个审批").font(Typo.caption).foregroundStyle(Palette.warning)
        }
      }
      .padding(.horizontal, 8)
      .padding(.top, 4)
      if workspace.botSupported {
        HStack(spacing: 6) {
          TextField("问 \(workspace.bots.first?.name ?? "Bot")…", text: $question)
            .textFieldStyle(.loom)
            .onSubmit(ask)
            .accessibilityIdentifier("menubar-ask")
          Button(action: ask) { Image(systemName: "arrow.up") }
            .buttonStyle(.loom(.primary, small: true))
            .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
      }
      if waiting.isEmpty {
        Text("没有需要处理的对话").font(Typo.caption).foregroundStyle(Palette.text3)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 14)
      }
      ForEach(waiting) { s in
        Button {
          workspace.open(s.id, kind: s.kind)
        } label: {
          HStack(spacing: 8) {
            AttentionIndicator(attention: s.attention).frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
              Text(s.title.isEmpty ? "未命名" : s.title).lineLimit(1)
              Text(s.kind == .chat ? "Chat · \(s.attention.label)" : "Research · \(s.attention.label)")
                .font(Typo.caption).foregroundStyle(Palette.text3)
            }
            Spacer(minLength: 0)
          }
        }
        .buttonStyle(RowButtonStyle(selected: false))
        .accessibilityIdentifier("menubar-" + s.id)
        ForEach(workspace.pending.filter { $0.conversation == s.id }, id: \.id) { request in
          HStack(spacing: 6) {
            Text("\(request.tool) · \(request.detail)")
              .font(Typo.monoSmall).foregroundStyle(Palette.text2)
              .lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            Button("拒绝") { workspace.answer(approval: request.id.uuidString, allow: false) }
              .buttonStyle(.loom(.ghost, small: true))
            Button("允许") { workspace.answer(approval: request.id.uuidString, allow: true) }
              .buttonStyle(.loom(.primary, small: true))
              .accessibilityIdentifier("menubar-allow-" + request.id.uuidString)
          }
          .padding(.leading, 30)
          .padding(.trailing, 8)
          .padding(.bottom, 4)
        }
      }
      Divider().padding(.vertical, 2)
      if workspace.botSupported {
        Button("打开 \(workspace.bots.first?.name ?? "Bot")") { workspace.openBot() }
          .buttonStyle(RowButtonStyle(selected: false))
      }
      Button("打开 Loom") {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
      }
      .buttonStyle(RowButtonStyle(selected: false))
    }
    .font(Typo.ui)
    .padding(6)
    .frame(width: 300)
  }

  private func ask() {
    let text = question
    question = ""
    workspace.askBot(text)
  }
}
