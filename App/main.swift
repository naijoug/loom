import LoomCore
import SwiftUI

superviseIfRequested()
LoomApp.main()

/// Loom keeps one window: Chat, Research, terminals and settings are pages inside it.
struct LoomApp: App {
  @StateObject private var workspace = Workspace()
  var body: some Scene {
    Window("Loom", id: "main") {
      WorkspaceView(workspace: workspace).frame(minWidth: 820, minHeight: 520)
    }
    .defaultSize(width: 1180, height: 760)
    .windowToolbarStyle(.unifiedCompact)
    .commands {
      CommandGroup(replacing: .newItem) {
        Button("新对话") { workspace.select(nil) }.keyboardShortcut("n")
      }
      CommandGroup(replacing: .appSettings) {
        Button("Agent 设置…") { workspace.page = .settings }.keyboardShortcut(",")
      }
      CommandMenu("前往") {
        Button("Chat") { workspace.change(.chat) }.keyboardShortcut("1")
        Button("Research") { workspace.change(.research) }.keyboardShortcut("2")
        Button("终端") { workspace.page = .terminals }.keyboardShortcut("3")
        Button("Agent 设置") { workspace.page = .settings }.keyboardShortcut("4")
      }
    }
  }
}
