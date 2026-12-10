import LoomCore
import SwiftUI

superviseIfRequested()
LoomApp.main()

/// Loom keeps one window: Chat, Research, terminals and settings are pages inside it.
struct LoomApp: App {
  @StateObject private var workspace = Workspace()
  var body: some Scene {
    Window("Loom", id: "main") {
      WorkspaceView(workspace: workspace).frame(minWidth: 900, minHeight: 560)
    }
    .defaultSize(width: 1280, height: 820)
    .windowStyle(.hiddenTitleBar)
    .commands {
      CommandGroup(replacing: .newItem) {
        Button("新对话") { workspace.select(nil) }.keyboardShortcut("n")
      }
      CommandGroup(replacing: .appSettings) {
        Button("Agent 设置…") { workspace.page = .settings }.keyboardShortcut(",")
      }
      CommandGroup(before: .sidebar) {
        Button(workspace.sidebarVisible ? "隐藏侧栏" : "显示侧栏") {
          withAnimation(.snappy(duration: 0.25)) { workspace.sidebarVisible.toggle() }
        }.keyboardShortcut("s", modifiers: [.control, .command])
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
