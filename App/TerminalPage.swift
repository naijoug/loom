import AppKit
import LoomCore
import SwiftTerm
import SwiftUI

/// Native agent terminals as a page of the main window. Leaving the page
/// detaches the view; the process keeps running in loomd.
struct TerminalPage: View {
  @ObservedObject var workspace: Workspace
  @State private var sessions = [TerminalInfo]()
  @State private var selection: String?
  @State private var connectionID = UUID()
  @State private var agent = Agent.codex
  @State private var project: String?
  @State private var message: String?
  @State private var starting = false
  @State private var hook = false
  var body: some View {
    HStack(spacing: 0) {
      sidebar.frame(width: 250)
      Divider()
      detail.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      VStack(spacing: 8) {
        if let message {
          NoticeBanner(text: message, tint: .red) {
            Button {
              self.message = nil
            } label: {
              Image(systemName: "xmark")
            }.buttonStyle(.borderless).accessibilityLabel("关闭")
          }
        }
        if let request = workspace.permission {
          ApprovalCard(workspace: workspace, request: request)
        }
      }
      .padding(.horizontal, 16)
      .padding(.bottom, message == nil && workspace.permission == nil ? 0 : 12)
    }
    .task {
      if !workspace.terminalAgents.contains(where: { $0.agent == agent }),
        let first = workspace.terminalAgents.first
      {
        agent = first.agent
      }
      project = workspace.project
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

  /// New-terminal form on top, running and finished sessions below.
  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 10) {
        Text("新建终端").font(.subheadline.weight(.semibold))
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
          GridRow {
            Text("Agent").foregroundStyle(.secondary)
            Picker("Agent", selection: $agent) {
              ForEach(workspace.terminalAgents) { Text($0.agent.name).tag($0.agent) }
            }.labelsHidden()
          }
          GridRow {
            Text("目录").foregroundStyle(.secondary)
            Picker("工作目录", selection: $project) {
              Text("独立目录").tag(String?.none)
              ForEach(workspace.projects) { Text($0.name).tag(Optional($0.id)) }
            }.labelsHidden()
          }
        }
        HStack(spacing: 8) {
          Button {
            start(login: false)
          } label: {
            Label("新建终端", systemImage: "plus").frame(maxWidth: .infinity)
          }
          .buttonStyle(.borderedProminent)
          .accessibilityIdentifier("terminal-new")
          Button("登录") { start(login: true) }
            .help("运行该 Agent 的登录命令")
            .accessibilityIdentifier("terminal-login")
          Menu {
            Toggle(
              "Claude Code 状态钩子",
              isOn: Binding(
                get: { hook },
                set: { enabled in
                  do {
                    try workspace.db?.setTerminalHook(enabled)
                    hook = enabled
                  } catch { message = error.localizedDescription }
                }))
          } label: {
            Image(systemName: "ellipsis")
          }
          .menuStyle(.borderlessButton)
          .menuIndicator(.hidden)
          .fixedSize()
          .accessibilityLabel("终端设置")
        }
        .disabled(starting || workspace.terminalAgents.isEmpty)
      }
      .font(.callout)
      .padding(14)
      Divider()
      Text("会话")
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 4)
      ScrollView {
        VStack(alignment: .leading, spacing: 2) {
          if sessions.isEmpty {
            Text("还没有终端").font(.callout).foregroundStyle(.tertiary).padding(8)
          }
          ForEach(sessions) { s in
            Button {
              message = nil
              connectionID = UUID()
              selection = s.id
            } label: {
              HStack(spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                  if let agent = Agent(rawValue: s.agent) {
                    AgentAvatar(agent: agent, size: 26)
                  } else {
                    Image(systemName: "terminal").frame(width: 26, height: 26)
                  }
                  Circle()
                    .fill(color(s))
                    .frame(width: 8, height: 8)
                    .overlay(Circle().strokeBorder(SwiftUI.Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
                }
                VStack(alignment: .leading, spacing: 1) {
                  Text((Agent(rawValue: s.agent)?.name ?? s.agent) + (s.login ? " · 登录" : ""))
                    .lineLimit(1)
                  Text(URL(fileURLWithPath: s.directory).lastPathComponent + " · " + label(s))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
              }
            }
            .buttonStyle(RowButtonStyle(selected: selection == s.id))
            .accessibilityIdentifier("terminal-session-" + s.id)
          }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
      }
    }
  }

  @ViewBuilder private var detail: some View {
    if let id = selection, let db = workspace.db, let s = sessions.first(where: { $0.id == id }) {
      VStack(spacing: 0) {
        HStack(spacing: 10) {
          if let agent = Agent(rawValue: s.agent) { AgentAvatar(agent: agent, size: 22) }
          VStack(alignment: .leading, spacing: 1) {
            Text(Agent(rawValue: s.agent)?.name ?? s.agent).font(.callout.weight(.semibold))
            Text(s.directory)
              .font(.caption)
              .foregroundStyle(.secondary)
              .lineLimit(1)
              .truncationMode(.middle)
          }
          Text(label(s))
            .font(.caption.weight(.medium))
            .foregroundStyle(color(s))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color(s).opacity(0.12), in: Capsule())
          Spacer(minLength: 8)
          Button("断开") { selection = nil }
            .help("断开显示，进程继续在后台运行")
            .accessibilityIdentifier("terminal-detach")
          if s.exitCode == nil {
            Button("结束进程", role: .destructive) {
              do { try db.stopTerminal(id) } catch { message = error.localizedDescription }
            }
          }
        }
        .controlSize(.small)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        Divider()
        TerminalSurface(db: db, id: id) { message = $0 }.id(connectionID)
          .padding(6)
          .background(SwiftUI.Color(nsColor: .textBackgroundColor))
      }
    } else if workspace.terminalAgents.isEmpty {
      ContentUnavailableView {
        Label("请先启用本机 Agent", systemImage: "terminal")
      } description: {
        Text("终端会在 loomd 中运行所选 Agent 的交互界面。")
      } actions: {
        Button("打开 Agent 设置") { workspace.page = .settings }
      }
    } else {
      ContentUnavailableView(
        "选择或新建终端", systemImage: "terminal",
        description: Text("离开此页面后终端继续运行，回到这里选择会话即可重新接入。"))
    }
  }

  private func label(_ s: TerminalInfo) -> String {
    if let code = s.exitCode { return "已退出 · \(code)" }
    return [
      "unknown": "状态未知", "idle": "空闲", "working": "工作中", "done": "已完成", "blocked": "等待输入",
      "error": "错误",
    ][s.status] ?? s.status
  }
  private func color(_ s: TerminalInfo) -> SwiftUI.Color {
    if s.exitCode != nil { return .secondary }
    switch s.status {
    case "working": return .blue
    case "idle", "done": return .green
    case "blocked": return .orange
    case "error": return .red
    default: return .gray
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
        selection = s.id
      } catch { message = error.localizedDescription }
    }
  }
}

private struct TerminalSurface: NSViewRepresentable {
  let db: DaemonClient
  let id: String
  let error: (String) -> Void
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeNSView(context: Context) -> NativeTerminalView {
    let v = NativeTerminalView(frame: NSRect(x: 0, y: 0, width: 640, height: 360))
    v.setAccessibilityElement(true)
    v.setAccessibilityRole(.textArea)
    v.setAccessibilityLabel("终端输入和输出")
    v.setAccessibilityIdentifier("terminal-display")
    v.terminalDelegate = context.coordinator
    context.coordinator.start(v)
    return v
  }
  func updateNSView(_ nsView: NativeTerminalView, context: Context) {}
  static func dismantleNSView(_ nsView: NativeTerminalView, coordinator: Coordinator) {
    nsView.terminalDelegate = nil
    coordinator.disconnect()
  }

  final class Coordinator: TerminalViewDelegate {
    let surface: TerminalSurface
    let token = UUID().uuidString
    private let sender = DispatchQueue(label: "loom.terminal.input")
    private var senderClosed = false  // sender only
    private var inputOffset = 0  // sender only
    private var reader: Task<Void, Never>?
    private var active = true  // main thread only
    init(_ surface: TerminalSurface) { self.surface = surface }
    func start(_ view: NativeTerminalView) {
      let db = surface.db
      let id = surface.id
      let token = token
      sender.async { [self, view] in
        do {
          _ = try db.attachTerminal(id, token: token)
          DispatchQueue.main.async { [weak self, weak view] in
            guard let self, let view, self.active else { return }
            self.sizeChanged(
              source: view, newCols: view.getTerminal().cols, newRows: view.getTerminal().rows)
            view.window?.makeFirstResponder(view)
            self.reader = Task.detached { [weak self, weak view] in
              var offset = 0
              do {
                while !Task.isCancelled {
                  let page = try db.terminalOutput(id, token: token, offset: offset)
                  if Task.isCancelled { return }
                  if !page.bytes.isEmpty {
                    await MainActor.run { [weak view] in view?.display(page.bytes) }
                  }
                  offset = page.next
                  if page.exitCode != nil { return }
                }
              } catch { if !Task.isCancelled { self?.failed(error) } }
            }
          }
        } catch { self.failed(error) }
      }
    }
    private func failed(_ error: Error) {
      DispatchQueue.main.async { [weak self] in
        guard let self, self.active else { return }
        self.surface.error(error.localizedDescription)
        self.disconnect()
      }
    }
    func disconnect() {
      guard active else { return }
      active = false
      reader?.cancel()
      sender.async { [surface, token] in try? surface.db.detachTerminal(surface.id, token: token) }
    }
    func send(source: TerminalView, data: ArraySlice<UInt8>) {
      guard active else { return }
      let bytes = Data(data)
      sender.async {
        guard !self.senderClosed else { return }
        do {
          var pos = 0
          while pos < bytes.count {
            let upper = min(pos + 16384, bytes.count)
            try self.surface.db.terminalInput(
              self.surface.id, token: self.token, offset: self.inputOffset,
              data: bytes.subdata(in: pos..<upper))
            self.inputOffset += upper - pos
            pos = upper
          }
        } catch {
          self.senderClosed = true
          self.failed(error)
        }
      }
    }
    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
      guard active, newCols >= 2, newRows >= 1 else { return }
      sender.async {
        do {
          try self.surface.db.resizeTerminal(
            self.surface.id, token: self.token, columns: min(newCols, 400), rows: min(newRows, 160))
        } catch { self.failed(error) }
      }
    }
    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    func clipboardCopy(source: TerminalView, content: Data) {}
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
      guard let url = URL(string: link), let scheme = url.scheme?.lowercased(),
        ["https", "http"].contains(scheme), url.host != nil
      else { return }
      NSWorkspace.shared.open(url)
    }
  }
}
