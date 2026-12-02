import LoomCore
import SwiftUI

struct ReferenceView: View {
  let workspace: Workspace
  let turn: Turn
  @State private var refs = [Citation]()
  @State private var source: String?
  @State private var title = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      if !turn.answer.isEmpty {
        AnswerText(text: turn.answer) { url in
          let key = String(url.absoluteString.dropFirst("loom-src:".count)).removingPercentEncoding
          if let ref = refs.first(where: {
            $0.id == key
              || ($0.firstLine == $0.lastLine && $0.path + "#L" + String($0.firstLine) == key)
          }) {
            open(ref)
          } else {
            title = "Source"
            source = "Unverified source reference"
          }
        }.textSelection(.enabled)
      }
      ForEach(refs) { ref in
        Button {
          open(ref)
        } label: {
          Label(
            ref.id,
            systemImage: ref.verified ? "doc.text.magnifyingglass" : "exclamationmark.triangle")
        }
      }
    }
    .task(id: turn.status) { refs = (try? workspace.db?.citations(turn.id)) ?? [] }
    .sheet(isPresented: Binding(get: { source != nil }, set: { if !$0 { source = nil } })) {
      VStack(alignment: .leading) {
        HStack {
          Text(title).font(.headline)
          Spacer()
          Button("Done") { source = nil }
        }
        Divider()
        ScrollView([.horizontal, .vertical]) {
          Text(source ?? "").font(.system(.body, design: .monospaced)).textSelection(.enabled)
        }
      }.padding(20).frame(minWidth: 520, minHeight: 280)
    }
  }
  private func open(_ ref: Citation) {
    title = ref.id
    do {
      let result = try workspace.db?.source(turn.id, citation: ref)
      source =
        ((result?.changed ?? false) ? "Source changed since this report.\n\n" : "")
        + (result?.text ?? "")
    } catch { source = error.localizedDescription }
  }
}
