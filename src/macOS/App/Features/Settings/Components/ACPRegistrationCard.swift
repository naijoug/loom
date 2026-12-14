import AppKit
import LoomCore
import SwiftUI

/// Card for registering a generic ACP agent.

struct ACPRegistrationCard: View {
  @ObservedObject var workspace: Workspace
  let close: () -> Void
  @State private var candidates = [ACPCandidate]()
  @State private var choice = ""
  @State private var key = ""
  @State private var launcher = ""
  @State private var arguments = ""
  @State private var working = false
  @State private var failure = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Image(systemName: "point.3.connected.trianglepath.dotted")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Palette.accent)
          .frame(width: 28, height: 28)
          .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: 7))
        Text("添加 ACP Agent").font(Typo.heading).foregroundStyle(Palette.text)
        Spacer()
        Button {
          close()
        } label: {
          Image(systemName: "xmark")
        }.buttonStyle(.icon).disabled(working).accessibilityLabel("关闭")
      }
      Picker("本机程序", selection: $choice) {
        Text("自定义程序").tag("")
        ForEach(candidates) { Text($0.command).tag($0.id) }
      }
      .font(Typo.ui)
      .accessibilityIdentifier("acp-candidate")
      if choice.isEmpty {
        TextField("标识（小写字母、数字、短横线）", text: $key)
          .textFieldStyle(.loom)
          .accessibilityIdentifier("acp-key")
        HStack {
          TextField("命令名称", text: $launcher)
            .textFieldStyle(.loomMono)
            .accessibilityIdentifier("acp-program")
          Button("选择程序…") {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = false
            if panel.runModal() == .OK, let file = panel.url { launcher = file.path }
          }
          .buttonStyle(.loom(small: true))
        }
        TextField("启动参数，每行一个", text: $arguments, axis: .vertical)
          .textFieldStyle(.loomMono)
          .lineLimit(1...5)
      }
      Text("连接测试会启动所选程序并协商 ACP v1。通用启动器仅用于明确授权的 Chat。")
        .font(Typo.caption).foregroundStyle(Palette.text3)
      if !failure.isEmpty { NoticeBanner(text: failure, tint: Palette.danger) }
      HStack {
        Spacer()
        Button("取消") { close() }.buttonStyle(.loom(.ghost, small: true)).disabled(working)
        Button {
          register()
        } label: {
          HStack(spacing: 6) {
            if working { ProgressView().controlSize(.small) }
            Text(working ? "正在连接…" : "测试并添加")
          }
        }
        .buttonStyle(.loom(.primary, small: true))
        .disabled(working || (choice.isEmpty && (key.isEmpty || launcher.isEmpty)))
        .accessibilityIdentifier("acp-register")
      }
    }
    .padding(18)
    .card()
    .overlay(
      RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.accent.opacity(0.35), lineWidth: 1)
    )
    .transition(.move(edge: .top).combined(with: .opacity))
    .task {
      guard let db = workspace.db else { return }
      do {
        db.useEnvironment(await ShellEnvironment.shared.snapshot())
        candidates = try await Task.detached { try db.discoverACP() }.value
        choice =
          candidates.first(where: { c in
            !workspace.localAgents.contains { $0.agent.rawValue == "acp." + c.id }
          })?.id ?? ""
      } catch { failure = error.localizedDescription }
    }
  }

  private func register() {
    guard let db = workspace.db else { return }
    let preset = candidates.first { $0.id == choice }
    let id = preset?.id ?? key
    let command = preset?.command ?? launcher
    let args = preset?.arguments ?? arguments.split(separator: "\n").map(String.init)
    working = true
    failure = ""
    Task {
      defer { working = false }
      do {
        _ = try await Task.detached {
          try db.registerACP(key: id, command: command, arguments: args)
        }.value
        workspace.refreshAgents()
        close()
      } catch { failure = error.localizedDescription }
    }
  }
}
