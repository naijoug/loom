import LoomCore
import SwiftUI

/// Button that puts text (an earlier question, an unsent draft) back into the composer.

/// Reuse a previous question without silently discarding an in-progress draft.
struct InsertDraftButton: View {
  @ObservedObject var workspace: Workspace
  let text: String
  var recovering = false
  @State private var choosing = false

  var body: some View {
    HStack(spacing: 6) {
      if choosing {
        Button("追加") { insert(append: true) }
        Button("替换草稿") { insert(append: false) }
        Button("取消") { choosing = false }
      } else {
        Button(recovering ? "取回原文" : "编辑后发送") {
          if workspace.draft.isEmpty { insert(append: false) } else { choosing = true }
        }
        .accessibilityIdentifier(recovering ? "recover-draft" : "turn-edit")
      }
    }
    .buttonStyle(.loom(small: true))
    .onChange(of: workspace.draftKey) { choosing = false }
  }

  private func insert(append: Bool) {
    workspace.insertDraft(text, append: append, recovering: recovering)
    choosing = false
  }
}
