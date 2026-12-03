import LoomCore
import SwiftUI

superviseIfRequested()
LoomApp.main()

struct LoomApp: App {
  @StateObject private var workspace = Workspace()
  var body: some Scene {
    WindowGroup("Loom") { WorkspaceView(workspace: workspace).frame(minWidth: 740, minHeight: 480) }
      .defaultSize(width: 1080, height: 720)
    Settings { AgentSettingsView(workspace: workspace) }
  }
}
