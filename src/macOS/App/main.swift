import LoomCore
import SwiftUI

// Entry point of Loom.app. Starts the supervisor hook, then declares the single main window
// (Window/WorkspaceView), the menu commands (new conversation, Chat / Research / Terminal,
// Agent settings, Check for Updates) and the menu bar extra. Updates run through State/Updater. App state lives in State/Workspace; the pages live
// in Features/, and views shared by several pages live in Components/.

superviseIfRequested()
LoomApp.main()

/// Loom keeps one window: Chat, Research, terminals and settings are pages inside it.
struct LoomApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
  @StateObject private var workspace = Workspace()
  @StateObject private var updater = Updater.shared
  @AppStorage(AttentionSettings.menuBar) private var menuBar = "active"
  @AppStorage(FontSettings.interfaceKey) private var interfaceFont = FontSettings.defaultInterface.rawValue
  @AppStorage(FontSettings.codeKey) private var codeFont = FontSettings.defaultCode.rawValue
  @AppStorage(FontSettings.sizeKey) private var textSize = TextSize.standard.rawValue
  @AppStorage(AppearanceMode.key) private var appearance = AppearanceMode.system.rawValue
  init() { FontSettings.registerBundledFonts() }
  private var showsMenuBar: Binding<Bool> {
    Binding(
      get: {
        menuBar == "always" || (menuBar == "active" && !workspace.needingAttention.isEmpty)
      },
      set: { if !$0 { menuBar = "off" } })
  }
  var body: some Scene {
    Window("Loom", id: "main") {
      // Typo reads the font settings when views are built; rebuild them when one changes.
      WorkspaceView(workspace: workspace)
        .frame(minWidth: WindowLayout.minimum.width, minHeight: WindowLayout.minimum.height)
        .id(interfaceFont + "|" + codeFont + "|" + textSize)
        .onChange(of: appearance, initial: true) {
          (AppearanceMode(rawValue: appearance) ?? .system).apply()
        }
    }
    .defaultSize(WindowLayout.fallback)
    .windowStyle(.hiddenTitleBar)
    .commands {
      CommandGroup(after: .appInfo) {
        if updater.isAvailable {
          Button("检查更新…") { updater.check() }.disabled(!updater.canCheck)
        }
      }
      CommandGroup(replacing: .newItem) {
        Button(workspace.kind.newTitle) { workspace.newConversation() }.keyboardShortcut("n")
        Button("搜索对话…") {
          if workspace.page == .settings { workspace.page = .conversations }
          workspace.sidebarVisible = true
          workspace.searchRequest += 1
        }.keyboardShortcut("f", modifiers: [.command, .shift])
      }
      CommandGroup(replacing: .appSettings) {
        Button("设置…") { workspace.page = .settings }.keyboardShortcut(",")
      }
      CommandGroup(before: .sidebar) {
        Button(workspace.sidebarVisible ? "隐藏侧栏" : "显示侧栏") {
          withAnimation(.snappy(duration: 0.25)) { workspace.sidebarVisible.toggle() }
        }.keyboardShortcut("s", modifiers: [.control, .command])
      }
      CommandGroup(after: .windowSize) {
        Button("恢复默认窗口大小") {
          UserDefaults.standard.removeObject(forKey: WindowLayout.sidebarKey)
          WindowLayout.restoreDefault(NSApp.mainWindow ?? NSApp.windows.first { $0.canBecomeMain })
        }
      }
      CommandMenu("前往") {
        Button("Chat") { workspace.change(.chat) }.keyboardShortcut("1")
        Button("Research") { workspace.change(.research) }.keyboardShortcut("2")
        Button("计划") { workspace.page = .plan }.keyboardShortcut("3")
        Button("资料库") { workspace.page = .library }.keyboardShortcut("4")
        Button("终端") { workspace.page = .terminals }.keyboardShortcut("5")
        Button("设置") { workspace.page = .settings }.keyboardShortcut("6")
      }
    }
    MenuBarExtra(isInserted: showsMenuBar) {
      MenuBarPanel(workspace: workspace)
    } label: {
      let approvals = workspace.approvalCount
      Image(systemName: approvals > 0 ? "bell.badge.fill" : "circle.hexagongrid")
      if approvals > 0 { Text("\(approvals)") }
    }
    .menuBarExtraStyle(.window)
  }
}
