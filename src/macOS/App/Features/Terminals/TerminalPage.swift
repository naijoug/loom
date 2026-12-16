import AppKit
import LoomCore
import SwiftTerm
import SwiftUI

/// Native agent terminals as a page of the main window: a tab per session, a
/// launcher for new ones and a dark terminal card. Leaving the page detaches the
/// view; the process keeps running in loomd and the tab reattaches on return.
struct TerminalPage: View {
  @ObservedObject var workspace: Workspace
  @State private var sessions = [TerminalInfo]()
  @State private var connectionID = UUID()
  @State private var agent = Agent.codex
  @State private var project: String?
  @State private var message: String?
  @State private var starting = false
  @State private var hook = false
  @State private var directoryQuery = ""

  private var running: Int { sessions.filter { $0.exitCode == nil }.count }

  var body: some View {
    VStack(spacing: 0) {
      PageHeader(workspace: workspace, title: "终端") {
        Text(
          sessions.isEmpty
            ? "在 loomd 中运行 Agent 的原生交互界面"
            : "\(running) 个运行中 · 共 \(sessions.count) 个会话 · 离开页面后继续运行"
        )
        .font(Typo.caption)
        .foregroundStyle(Palette.text3)
      } actions: {
        if workspace.terminal != nil {
          Button {
            workspace.terminal = nil
          } label: {
            Label("新建终端", systemImage: "plus")
          }
          .buttonStyle(.loom(small: true))
        }
      }
      if !sessions.isEmpty { tabBar }
      content.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .background(Palette.canvas)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      VStack(spacing: 8) {
        if let message {
          NoticeBanner(text: message, tint: Palette.danger) {
            Button {
              self.message = nil
            } label: {
              Image(systemName: "xmark")
            }.buttonStyle(.icon).accessibilityLabel("关闭")
          }
        }
        if let request = workspace.pending.first {
          ApprovalLink(workspace: workspace, request: request)
        }
      }
      .padding(.horizontal, 16)
      .padding(.bottom, message == nil && workspace.pending.isEmpty ? 0 : 12)
    }
    .task {
      if !workspace.terminalAgents.contains(where: { $0.agent == agent }),
        let first = workspace.terminalAgents.first
      {
        agent = first.agent
      }
      project = workspace.project
      if let login = workspace.loginAgent {
        // Sent here by a failure card: run that agent's login command at once.
        workspace.loginAgent = nil
        agent = login
        start(login: true)
      }
      while !Task.isCancelled {
        if let db = workspace.db {
          do {
            let (list, enabled) = try await Task.detached {
              (try db.terminals(), try db.terminalHookEnabled())
            }.value
            if !Task.isCancelled {
              sessions = list
              hook = enabled
            }
          } catch { if !Task.isCancelled { message = error.localizedDescription } }
        }
        do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
      }
    }
    .onChange(of: workspace.terminalAgents.map(\.agent)) { _, agents in
      if !agents.contains(agent), let first = agents.first { agent = first }
    }
  }

  // MARK: Tabs

  private var tabBar: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 6) {
        ForEach(sessions) { s in
          Button {
            message = nil
            connectionID = UUID()
            workspace.terminal = s.id
          } label: {
            SessionTab(session: s, label: label(s), tint: color(s))
          }
          .buttonStyle(TabButtonStyle(selected: workspace.terminal == s.id))
          .opacity(s.exitCode == nil ? 1 : 0.6)
          .help(s.directory)
          .accessibilityIdentifier("terminal-session-" + s.id)
        }
        Button {
          workspace.terminal = nil
        } label: {
          Image(systemName: "plus")
        }
        .buttonStyle(.icon)
        .help("新建终端")
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
    }
    .frame(height: 48)
    .background(Palette.sidebar.opacity(0.5))
    .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
  }

  // MARK: Content

  @ViewBuilder private var content: some View {
    if let id = workspace.terminal, let db = workspace.db,
      let s = sessions.first(where: { $0.id == id })
    {
      terminal(s, db: db)
    } else if workspace.terminalAgents.isEmpty {
      VStack(spacing: 14) {
        LauncherIcon()
        Text("请先启用本机 Agent").font(Typo.heading).foregroundStyle(Palette.text)
        Text("终端会在 loomd 中运行所选 Agent 的交互界面。")
          .font(Typo.ui)
          .foregroundStyle(Palette.text2)
        Button("打开 Agent 设置") { workspace.openSettings(.agents) }.buttonStyle(.loom(small: true))
      }
      .padding(40)
    } else {
      launcher
    }
  }

  private func terminal(_ s: TerminalInfo, db: DaemonClient) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        if let agent = Agent(rawValue: s.agent) { AgentAvatar(agent: agent, size: 22) }
        Text((Agent(rawValue: s.agent)?.name ?? s.agent) + (s.login ? " · 登录" : ""))
          .font(Typo.uiMedium)
          .foregroundStyle(Palette.text)
        Text(abbreviate(s.directory))
          .font(Typo.monoSmall)
          .foregroundStyle(Palette.text3)
          .lineLimit(1)
          .truncationMode(.middle)
          .textSelection(.enabled)
        StatusPill(
          text: label(s), tint: color(s),
          live: s.exitCode == nil && ["working", "unknown", "blocked"].contains(s.status))
        Spacer(minLength: 8)
        Button {
          workspace.terminal = nil
        } label: {
          Label("断开", systemImage: "rectangle.portrait.and.arrow.right")
        }
        .buttonStyle(.loom(.ghost, small: true))
        .help("断开显示，进程继续在后台运行")
        .accessibilityIdentifier("terminal-detach")
        if s.exitCode == nil {
          Button("结束进程", role: .destructive) {
            do { try db.stopTerminal(s.id) } catch { message = error.localizedDescription }
          }
          .buttonStyle(.loom(.danger, small: true))
        }
      }
      .padding(.horizontal, 14)
      .frame(height: 44)
      .background(Palette.surface)
      .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
      TerminalSurface(db: db, id: s.id, caret: TerminalColors.caret(s.agent)) { message = $0 }
        .id(connectionID)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(SwiftUI.Color(nsColor: TerminalColors.background))
    }
    .overlay(alignment: .top) {
      if let agent = Agent(rawValue: s.agent) { Rectangle().fill(agent.skin.fill).frame(height: 2) }
    }
    .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner))
    .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.lineStrong, lineWidth: 1))
    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
    .environment(\.colorScheme, .dark)
    .padding(16)
  }

  // MARK: Launcher

  private var launcher: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        hero
        VStack(alignment: .leading, spacing: 8) {
          SectionLabel(text: "Agent")
          LazyVGrid(
            columns: Array(
              repeating: GridItem(.flexible(), spacing: 10),
              count: min(max(workspace.terminalAgents.count, 1), 4)),
            spacing: 10
          ) {
            ForEach(workspace.terminalAgents) { settings in
              Button {
                withAnimation(.snappy(duration: 0.22)) { agent = settings.agent }
              } label: {
                AgentTile(settings: settings, selected: agent == settings.agent)
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("terminal-agent-" + settings.agent.rawValue)
            }
          }
        }
        directories
        if agent == .claude { hookOption.transition(.opacity) }
        actionBar
      }
      .frame(minWidth: 0, maxWidth: 700, alignment: .leading)
      .padding(.horizontal, 28)
      .padding(.vertical, 28)
      .frame(maxWidth: .infinity)
    }
    .environment(\.agentSkin, agent.skin)
  }

  /// Agent-coloured header with a small live preview of the command about to run.
  /// The command preview drops out first when the window is narrow.
  private var hero: some View {
    ViewThatFits(in: .horizontal) {
      heroRow(preview: true)
      heroRow(preview: false)
    }
    .padding(20)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background {
      ZStack {
        Palette.surface
        LinearGradient(
          colors: [agent.tint.opacity(0.16), agent.tint.opacity(0.03)],
          startPoint: .topLeading, endPoint: .bottomTrailing)
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: 16))
    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(agent.tint.opacity(0.22), lineWidth: 1))
    .animation(.snappy(duration: 0.25), value: agent)
  }

  private func heroRow(preview: Bool) -> some View {
    HStack(alignment: .center, spacing: 18) {
      AgentAvatar(agent: agent, size: 58)
        .shadow(color: agent.tint.opacity(0.35), radius: 14, y: 5)
        .id(agent)
        .transition(.scale(scale: 0.85).combined(with: .opacity))
      VStack(alignment: .leading, spacing: 5) {
        Text("新建终端")
          .font(Typo.caption.weight(.semibold))
          .foregroundStyle(agent.tint)
        Text(agent.name)
          .font(.system(size: 22, weight: .semibold))
          .foregroundStyle(Palette.text)
        Text("运行 \(agent.name) 的原生交互界面。终端由 loomd 托管，离开页面后继续运行，可从标签重新接入。")
          .font(Typo.ui)
          .foregroundStyle(Palette.text2)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(minWidth: preview ? 260 : 0, maxWidth: .infinity, alignment: .leading)
      .layoutPriority(1)
      if preview {
        TerminalPreview(agent: agent, command: commandName, directory: directoryName)
      }
    }
  }

  private var filteredProjects: [Project] {
    let q = directoryQuery.trimmingCharacters(in: .whitespaces).lowercased()
    guard !q.isEmpty else { return workspace.projects }
    return workspace.projects.filter {
      $0.name.lowercased().contains(q) || $0.path.lowercased().contains(q)
    }
  }

  private var directories: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        SectionLabel(text: "工作目录")
        Spacer(minLength: 8)
        if workspace.projects.count > 5 {
          SearchField(text: $directoryQuery, prompt: "搜索项目").frame(width: 200)
        }
      }
      ScrollView {
        VStack(spacing: 2) {
          if directoryQuery.isEmpty {
            DirectoryRow(
              name: "独立目录", detail: "Loom 管理的临时工作目录", symbol: "tray",
              selected: project == nil, tint: agent.tint
            ) { project = nil }
          }
          ForEach(filteredProjects) { p in
            DirectoryRow(
              name: p.name, detail: abbreviate(p.path), symbol: "folder",
              selected: project == p.id, tint: agent.tint
            ) { project = p.id }
          }
          if filteredProjects.isEmpty && !directoryQuery.isEmpty {
            Text("没有匹配的项目")
              .font(Typo.ui)
              .foregroundStyle(Palette.text3)
              .frame(maxWidth: .infinity)
              .padding(.vertical, 18)
          }
        }
        .padding(6)
      }
      .frame(maxHeight: 248)
      .fixedSize(horizontal: false, vertical: true)
      .card()
    }
  }

  private var hookOption: some View {
    HStack(spacing: 12) {
      Image(systemName: "bell.badge")
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(agent.tint)
        .frame(width: 30, height: 30)
        .background(agent.skin.soft, in: RoundedRectangle(cornerRadius: 8))
      VStack(alignment: .leading, spacing: 2) {
        Text("Claude Code 状态钩子").font(Typo.uiMedium).foregroundStyle(Palette.text)
        Text("在会话标签上显示工作中、等待输入和已完成。")
          .font(Typo.caption)
          .foregroundStyle(Palette.text3)
      }
      Spacer(minLength: 8)
      Toggle(
        "Claude Code 状态钩子",
        isOn: Binding(
          get: { hook },
          set: { enabled in
            do {
              try workspace.db?.setTerminalHook(enabled)
              hook = enabled
            } catch { message = error.localizedDescription }
          })
      )
      .toggleStyle(.switch)
      .controlSize(.small)
      .tint(agent.tint)
      .labelsHidden()
    }
    .padding(12)
    .card()
  }

  /// What will run and where, with the login and start actions.
  private var actionBar: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text("将运行").font(Typo.caption).foregroundStyle(Palette.text3)
        HStack(spacing: 6) {
          Text(commandName).font(Typo.mono.weight(.medium)).foregroundStyle(Palette.text)
            .lineLimit(1).fixedSize()
          Text("于").font(Typo.caption).foregroundStyle(Palette.text3)
          Text(directoryName)
            .font(Typo.mono)
            .foregroundStyle(Palette.text2)
            .lineLimit(1)
            .truncationMode(.middle)
        }
      }
      .frame(minWidth: 0, alignment: .leading)
      Spacer(minLength: 8)
      Button("登录") { start(login: true) }
        .buttonStyle(.loom(.ghost))
        .help("运行 " + loginCommand)
        .accessibilityIdentifier("terminal-login")
      Button {
        start(login: false)
      } label: {
        HStack(spacing: 7) {
          if starting {
            RunningDots(tint: agent.skin.ink, size: 4)
          } else {
            Image(systemName: "terminal")
          }
          Text(starting ? "正在启动" : "新建终端")
          Text("↩").font(Typo.caption).opacity(0.7)
        }
        .padding(.horizontal, 8)
      }
      .buttonStyle(.skin())
      .keyboardShortcut(.defaultAction)
      .accessibilityIdentifier("terminal-new")
    }
    .disabled(starting)
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
    .card()
  }

  private var commandName: String {
    workspace.terminalAgents.first { $0.agent == agent }
      .flatMap { $0.resolvedPath.map { URL(fileURLWithPath: $0).lastPathComponent } } ?? agent.rawValue
  }

  private var directoryName: String {
    guard let project, let p = workspace.projects.first(where: { $0.id == project }) else {
      return "独立目录"
    }
    return abbreviate(p.path)
  }

  private var loginCommand: String {
    commandName + (agent == .codex ? " login" : " auth login")
  }

  private func abbreviate(_ path: String) -> String {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
  }

  private func label(_ s: TerminalInfo) -> String {
    if let code = s.exitCode { return "已退出 · \(code)" }
    return [
      "unknown": "运行中", "idle": "空闲", "working": "工作中", "done": "已完成", "blocked": "等待输入",
      "error": "错误",
    ][s.status] ?? s.status
  }
  private func color(_ s: TerminalInfo) -> SwiftUI.Color {
    if s.exitCode != nil { return Palette.text3 }
    switch s.status {
    case "working": return Palette.accent
    case "idle", "done", "unknown": return Palette.success
    case "blocked": return Palette.warning
    case "error": return Palette.danger
    default: return Palette.text3
    }
  }
  private func start(login: Bool) {
    guard let db = workspace.db else { return }
    starting = true
    message = nil
    let choice = agent
    let directory = project
    Task {
      defer { starting = false }
      do {
        _ = try await workspace.readySettings(choice)
        let s = try await Task.detached {
          try db.newTerminal(agent: choice, project: directory, login: login)
        }.value
        sessions = try db.terminals()
        connectionID = UUID()
        workspace.terminal = s.id
      } catch { message = error.localizedDescription }
    }
  }
}
