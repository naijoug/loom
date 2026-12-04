import LoomCore
import SwiftUI

superviseIfRequested()
LoomApp.main()

struct LoomApp: App {
  @StateObject private var workspace = Workspace()
  var body: some Scene {
    WindowGroup("Loom") { WorkspaceView(workspace: workspace).frame(minWidth: 740, minHeight: 480) }
      .defaultSize(width: 1080, height: 720)
    Window("终端", id: "terminals") {
      TerminalWindow(workspace: workspace).frame(minWidth: 700, minHeight: 400)
    }
    .defaultSize(width: 980, height: 620)
    Settings { AgentSettingsView(workspace: workspace) }
  }
}
