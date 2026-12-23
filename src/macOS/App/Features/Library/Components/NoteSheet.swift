import LoomCore
import SwiftUI

/// A Markdown note or report from the library, over the page. Links to other notes open here,
/// links to a section scroll to it.
struct NoteSheet: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var model: LibraryModel
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        if model.notes.count > 1 {
          Button { model.notes.removeLast() } label: { Image(systemName: "chevron.left") }
            .buttonStyle(.icon).help("返回").accessibilityLabel("返回上一篇")
        }
        Text(model.notes.last?.title ?? "").font(Typo.heading).lineLimit(1)
        Spacer()
        Button("完成") { dismiss() }.buttonStyle(.loom(.primary)).keyboardShortcut(.cancelAction)
      }
      .padding(16)
      Divider()
      if let note = model.notes.last { DocumentView(text: note.text) { model.follow($0, workspace.db) }.id(note.id) }
    }
    .frame(width: 780, height: 600)
    .background(Palette.canvas)
  }
}
