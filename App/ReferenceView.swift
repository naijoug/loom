import LoomCore
import SwiftUI

/// Research answer with its source references. Opening a reference shows the
/// re-verified lines in the window's inspector column.
struct ReferenceView: View {
  @ObservedObject var workspace: Workspace
  let turn: Turn
  @State private var refs = [Citation]()
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if !turn.answer.isEmpty {
        AnswerText(text: turn.answer) { url in
          if let ref = refs.first(where: { $0.matches(url) }) {
            workspace.openSource(turn, ref)
          } else {
            workspace.source = SourcePreview(
              title: url.absoluteString, text: "这条引用未通过校验。", failed: true)
          }
        }
      }
      if !refs.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          Text("引用 · \(refs.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
          FlowLayout(spacing: 6) {
            ForEach(refs) { ref in
              Button {
                workspace.openSource(turn, ref)
              } label: {
                Label(
                  ref.id,
                  systemImage: ref.verified ? "doc.text.magnifyingglass" : "exclamationmark.triangle")
              }
              .buttonStyle(ReferenceChipStyle(verified: ref.verified, active: workspace.source?.title == ref.id))
              .help(ref.verified ? "查看源码行" : "引用未通过校验")
            }
          }
        }
      }
    }
    .task(id: turn.status) { refs = (try? workspace.db?.citations(turn.id)) ?? [] }
  }
}

private struct ReferenceChipStyle: ButtonStyle {
  let verified: Bool
  let active: Bool
  func makeBody(configuration: Configuration) -> some View {
    let tint: Color = verified ? .accentColor : .orange
    configuration.label
      .font(.system(.caption, design: .monospaced))
      .lineLimit(1)
      .foregroundStyle(tint)
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .background(
        tint.opacity(active ? 0.22 : configuration.isPressed ? 0.18 : 0.1), in: Capsule())
      .overlay(Capsule().strokeBorder(tint.opacity(active ? 0.5 : 0.2), lineWidth: 0.5))
      .contentShape(Capsule())
  }
}
