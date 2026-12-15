import LoomCore
import SwiftUI

/// Inline card that lets the user allow or deny a pending tool approval. The agent's request
/// is shown the way it will act: the full command, or the diff it is about to write.

/// A readable form of the request details each agent sends.
struct ApprovalPreview {
  enum Body {
    case command(String)
    case diff(path: String, note: String?, patch: String)
    case text(String)
  }
  var title: String
  var reason: String?
  var location: String?
  var notes = [String]()
  var bodies = [Body]()

  init(_ request: PermissionRequest) {
    let agent = request.agent.name
    title = "\(agent) 请求使用 \(request.tool)"
    guard let data = request.detail.data(using: .utf8),
      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else {
      if !request.detail.isEmpty { bodies = [.text(request.detail)] }
      return
    }
    let cwd = json["cwd"] as? String
    location = cwd.map { ($0 as NSString).abbreviatingWithTildeInPath }
    let input = json["input"] as? [String: Any] ?? json["rawInput"] as? [String: Any] ?? [:]
    // Agents may report the project under /tmp or its resolved /private/tmp form.
    let roots = cwd.map { [$0, "/private" + $0, $0.hasPrefix("/private/") ? String($0.dropFirst(8)) : $0] } ?? []
    func relative(_ path: String) -> String {
      for root in roots where path.hasPrefix(root + "/") { return String(path.dropFirst(root.count + 1)) }
      return path
    }
    func string(_ value: Any?) -> String? {
      if let text = value as? String, !text.isEmpty { return text }
      if let parts = value as? [String], !parts.isEmpty { return parts.joined(separator: " ") }
      return nil
    }

    if let command = string(json["command"]) ?? string(input["command"]) {
      title = "\(agent) 想要运行命令"
      reason = string(json["reason"]) ?? string(input["description"])
      bodies = [.command(shellCommand(command))]
      if let network = json["network"], !(network is NSNull), (network as? Bool) != false {
        notes.append("需要网络访问")
      }
    } else if let changes = json["changes"] as? [[String: Any]] {
      // Codex: [{path, kind: {type: add|delete|update, move_path?}, diff}]
      for change in changes {
        guard let path = change["path"] as? String else { continue }
        let kind = (change["kind"] as? [String: Any])?["type"] as? String ?? change["kind"] as? String
        let diff = change["diff"] as? String ?? ""
        let note = ["add": "新建", "delete": "删除"][kind ?? ""]
          ?? ((change["kind"] as? [String: Any])?["move_path"] as? String).map { "移动到 " + relative($0) }
        let patch = kind == "add" && !diff.hasPrefix("@@") && !diff.hasPrefix("diff")
          ? DiffView.patch(old: "", new: diff) : diff
        bodies.append(.diff(path: relative(path), note: note, patch: patch))
      }
      title = bodies.count == 1 ? "\(agent) 想要修改文件" : "\(agent) 想要修改 \(bodies.count) 个文件"
    } else if let path = string(input["file_path"]) ?? string(input["notebook_path"]) {
      // Claude Code: Edit, MultiEdit, Write, NotebookEdit.
      let name = relative(path)
      if let content = input["content"] as? String {
        title = "\(agent) 想要写入文件"
        bodies = [.diff(path: name, note: "写入全部内容", patch: DiffView.patch(old: "", new: content))]
      } else if let edits = input["edits"] as? [[String: Any]] {
        title = "\(agent) 想要编辑文件"
        let patch = edits.map {
          DiffView.patch(old: $0["old_string"] as? String ?? "", new: $0["new_string"] as? String ?? "")
        }.joined(separator: "\n@@\n")
        bodies = [.diff(path: name, note: "\(edits.count) 处修改", patch: patch)]
      } else if let old = input["old_string"] as? String, let new = input["new_string"] as? String {
        title = "\(agent) 想要编辑文件"
        let all = input["replace_all"] as? Bool == true ? "替换所有匹配" : nil
        bodies = [.diff(path: name, note: all, patch: DiffView.patch(old: old, new: new))]
      } else if let source = input["new_source"] as? String {
        title = "\(agent) 想要编辑笔记本"
        bodies = [.diff(path: name, note: nil, patch: DiffView.patch(old: "", new: source))]
      }
    } else if let content = json["content"] as? [[String: Any]] {
      // ACP: tool call content with diffs or text.
      for item in content {
        if item["type"] as? String == "diff", let path = item["path"] as? String {
          let old = item["oldText"] as? String ?? ""
          bodies.append(.diff(path: relative(path), note: old.isEmpty ? "新建" : nil,
            patch: DiffView.patch(old: old, new: item["newText"] as? String ?? "")))
        } else if let text = (item["content"] as? [String: Any])?["text"] as? String {
          bodies.append(.text(text))
        }
      }
      if let name = json["title"] as? String { title = "\(agent) 请求：\(name)" }
    }
    if bodies.isEmpty {
      let pretty = (try? JSONSerialization.data(
        withJSONObject: json, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]))
        .map { String(decoding: $0, as: UTF8.self) } ?? request.detail
      bodies = [.text(pretty)]
    }
  }
}

/// Pending tool approval in the chat that owns it.
struct ApprovalCard: View {
  @ObservedObject var workspace: Workspace
  let request: PermissionRequest
  private var preview: ApprovalPreview { ApprovalPreview(request) }
  private var sessionLabel: String? {
    guard workspace.approveSessionSupported, let scope = request.sessionScope else { return nil }
    switch scope {
    case .edits: return "本会话允许所有编辑"
    case .command: return "本会话始终允许此命令"
    }
  }

  var body: some View {
    let preview = preview
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top, spacing: 10) {
        Image(systemName: "hand.raised.fill")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Palette.warning)
          .frame(width: 28, height: 28)
          .background(Palette.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 8) {
            Text(preview.title).font(Typo.uiMedium)
            if workspace.currentApprovals.count > 1 {
              Text("另有 \(workspace.currentApprovals.count - 1) 项等待")
                .font(Typo.caption).foregroundStyle(Palette.text3)
            }
          }
          if let reason = preview.reason {
            Text(reason).font(Typo.caption).foregroundStyle(Palette.text2)
              .fixedSize(horizontal: false, vertical: true)
          }
          HStack(spacing: 6) {
            if let location = preview.location {
              Label(location, systemImage: "folder").lineLimit(1).truncationMode(.middle)
            }
            ForEach(preview.notes, id: \.self) { note in
              Label(note, systemImage: "network").foregroundStyle(Palette.warning)
            }
          }
          .font(Typo.caption).foregroundStyle(Palette.text3)
        }
        Spacer(minLength: 0)
      }
      ScrollView(.vertical) {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(Array(preview.bodies.enumerated()), id: \.offset) { _, body in
            content(body)
          }
        }
      }
      .frame(maxHeight: 260)
      .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 8) {
        Button("停止回合") { workspace.stop(request.runID) }.buttonStyle(.loom(.danger, small: true))
        Spacer()
        Button { workspace.answer(request, allow: false) } label: {
          Text("拒绝") + Text("  ⌘D").foregroundStyle(Palette.text3)
        }
        .buttonStyle(.loom())
        .keyboardShortcut("d", modifiers: .command)
        .accessibilityIdentifier("approval-deny")
        if let sessionLabel {
          Button { workspace.answer(request, allow: true, remember: true) } label: {
            Text(sessionLabel)
          }
          .buttonStyle(.loom())
          .keyboardShortcut("y", modifiers: [.command, .shift])
          .help("在 Loom 后台服务运行期间，此对话不再为同类请求询问（⇧⌘Y）")
          .accessibilityIdentifier("approval-allow-session")
        }
        Button { workspace.answer(request, allow: true) } label: {
          Text("允许") + Text("  ⌘Y").foregroundStyle(.white.opacity(0.7))
        }
        .buttonStyle(.loom(.primary))
        .keyboardShortcut("y", modifiers: .command)
        .accessibilityIdentifier("approval-allow")
      }
    }
    .padding(14)
    .background(Palette.elevated, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
    .overlay(RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.warning.opacity(0.45), lineWidth: 1))
    .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
  }

  @ViewBuilder private func content(_ body: ApprovalPreview.Body) -> some View {
    switch body {
    case .command(let command):
      HStack(alignment: .top, spacing: 8) {
        Text("$").foregroundStyle(Palette.text3)
        Text(command).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .font(Typo.mono)
      .padding(10)
      .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
    case .diff(let path, let note, let patch):
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 6) {
          Image(systemName: "doc").font(.system(size: 10))
          Text(path).font(Typo.monoSmall.weight(.medium)).lineLimit(1).truncationMode(.middle)
          if let note { Text(note).font(Typo.caption).foregroundStyle(Palette.text3) }
          Spacer(minLength: 0)
        }
        .foregroundStyle(Palette.text2)
        .padding(.horizontal, 10).frame(height: 26)
        .background(Palette.hover.opacity(0.6))
        DiffView(patch: patch, maxLines: 400)
      }
      .background(Palette.sunken)
      .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
      .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Palette.line))
    case .text(let text):
      Text(text).font(Typo.monoSmall).textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
    }
  }
}
