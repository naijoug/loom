import LoomCore
import SwiftUI

struct WorkspaceView: View {
  @ObservedObject var workspace: Workspace
  @Environment(\.openWindow) private var openWindow
  @State private var confirmWrite = false
  var body: some View {
    NavigationSplitView {
      List {
        Section {
          ForEach(Kind.allCases, id: \.self) { kind in
            Button {
              workspace.change(kind)
            } label: {
              Label(
                kind == .chat ? "Chat" : "Research",
                systemImage: kind == .chat ? "bubble.left.and.bubble.right" : "books.vertical"
              )
              .fontWeight(workspace.kind == kind ? .semibold : .regular)
              .foregroundStyle(workspace.kind == kind ? Color.accentColor : .primary)
            }.buttonStyle(.plain).accessibilityIdentifier("section-" + kind.rawValue)
          }
        }
        ForEach(workspace.projects) { project in
          historySection(project.name, items: workspace.items.filter { $0.project == project.id })
        }
        historySection("No project", items: workspace.items.filter { $0.project == nil })
      }
      .safeAreaInset(edge: .bottom, spacing: 0) {
        VStack(spacing: 0) {
          Divider()
          Button {
            openWindow(id: "terminals")
          } label: {
            Label("终端", systemImage: "terminal").frame(maxWidth: .infinity, alignment: .leading)
              .contentShape(Rectangle())
          }.buttonStyle(.plain).padding(.horizontal, 14).padding(.top, 10).accessibilityIdentifier(
            "open-terminals")
          SettingsLink {
            Label("Agent 设置…", systemImage: "gearshape").frame(
              maxWidth: .infinity, alignment: .leading
            ).contentShape(Rectangle())
          }
          .buttonStyle(.plain).padding(14).accessibilityIdentifier("agent-settings")
        }
      }
      .navigationSplitViewColumnWidth(min: 190, ideal: 240, max: 320)
      .toolbar {
        Button {
          workspace.select(nil)
        } label: {
          Label("New", systemImage: "square.and.pencil")
        }.help("New conversation").keyboardShortcut("n")
      }
    } detail: {
      VStack(spacing: 0) {
        HStack {
          VStack(alignment: .leading, spacing: 3) {
            Text(
              workspace.item?.title.nilIfEmpty
                ?? (workspace.kind == .chat ? "New chat" : "New research")
            )
            .font(.title2.bold()).lineLimit(2)
            if let c = workspace.item {
              Text(
                c.agent.name + " · "
                  + (workspace.projects.first(where: { $0.id == c.project })?.name ?? "No project")
              ).font(.caption).foregroundStyle(.secondary)
            }
          }
          Spacer()
        }.padding(20)
        if workspace.selected == nil {
          HStack {
            Picker("Project", selection: $workspace.project) {
              Text(workspace.kind == .research ? "No project" : "Select project").tag(String?.none)
              ForEach(workspace.projects) { Text($0.name).tag(Optional($0.id)) }
            }
            Button {
              workspace.addProject()
            } label: {
              Image(systemName: "folder.badge.plus")
            }.help("Open project")
            if !workspace.composers.isEmpty {
              Picker("Agent", selection: $workspace.agent) {
                ForEach(workspace.composers) { Text($0.agent.name).tag($0.agent) }
              }.onChange(of: workspace.agent) { _, _ in workspace.model = "" }
              TextField(workspace.selectedAgent?.model ?? "Default model", text: $workspace.model)
                .frame(maxWidth: 160)
            }

          }.padding(.horizontal, 20).padding(.bottom, 12)
        }
        if workspace.selectedAgent?.available != true {
          HStack {
            Label(
              workspace.selected == nil
                ? (workspace.kind == .research
                  ? "请先启用支持只读 Research 的 Agent。" : "请先启用一个已安装的本机 Agent。")
                : "此会话的 Agent 已停用或找不到可执行文件。",
              systemImage: "info.circle")
            Spacer()
            SettingsLink { Text("打开 Agent 设置") }
          }.font(.callout).padding(.horizontal, 20).padding(.vertical, 8)
        }
        Divider()
        if workspace.turns.isEmpty {
          Spacer()
          ContentUnavailableView(
            workspace.kind == .chat ? "Start a conversation" : "Ask a research question",
            systemImage: workspace.kind == .chat ? "text.bubble" : "doc.text.magnifyingglass",
            description: Text(
              workspace.kind == .chat
                ? "Open a project and send your first message."
                : "Choose a project to include source references."))
          Spacer()
        } else {
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
              ForEach(workspace.turns) { t in
                VStack(alignment: .leading, spacing: 8) {
                  Text(t.question).font(.headline).textSelection(.enabled)
                  if !t.tools.isEmpty {
                    DisclosureGroup("Tool activity (\(t.tools.count))") {
                      Text(t.tools.joined(separator: " · ")).font(.caption)
                    }
                  }
                  if workspace.kind == .chat && !t.answer.isEmpty {
                    AnswerText(text: t.answer).textSelection(.enabled).frame(
                      maxWidth: .infinity, alignment: .leading)
                  }
                  if workspace.kind == .research { ReferenceView(workspace: workspace, turn: t) }
                  if t.status == "completed" && !t.detail.isEmpty {
                    Text(t.detail).font(.caption).foregroundStyle(.secondary)
                  }
                  if t.status != "completed" {
                    HStack {
                      Text(t.status + (t.detail.isEmpty ? "" : " · " + t.detail)).font(.caption)
                        .foregroundStyle(.secondary)
                      if workspace.kind == .research && t.id == workspace.turns.last?.id
                        && t.status != "running"
                      {
                        Button("Retry") { workspace.send(retry: t) }
                      }
                    }
                  }
                }
                Divider()
              }
            }.padding(20)
          }
        }
        Divider()
        VStack(spacing: 8) {
          TextEditor(text: Binding(get: { workspace.draft }, set: { workspace.draft = $0 }))
            .font(.body).frame(minHeight: 50, maxHeight: 76).accessibilityLabel("Message")
          HStack {
            if workspace.kind == .chat {
              Toggle(
                workspace.selectedAgent?.agent.isCustomACP == true
                  ? "使用此 ACP 程序的本机权限" : "Allow project edits this turn",
                isOn: $workspace.writeAccess
              ).toggleStyle(
                .checkbox
              ).accessibilityIdentifier("turn-write")
              if workspace.writeAccess {
                Text(
                  workspace.selectedAgent?.agent.isCustomACP == true
                    ? "审批由 Agent 发起"
                    : workspace.selectedAgent?.toolApprovals == true ? "按请求逐项审批" : "仅回合授权"
                )
                .font(.caption).foregroundStyle(.secondary)
              }
            } else {
              Label("Read-only", systemImage: "lock").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if workspace.turns.last?.status == "running" {
              Button("Stop") { workspace.stop() }
            } else {
              Button("Send") {
                if workspace.writeAccess { confirmWrite = true } else { workspace.send() }
              }
              .buttonStyle(.borderedProminent).keyboardShortcut(.return, modifiers: .command)
              .disabled(
                workspace.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  || (workspace.selected == nil && workspace.kind == .chat
                    && workspace.project == nil)
                  || (workspace.selectedAgent?.agent.isCustomACP == true && !workspace.writeAccess)
                  || workspace.selectedAgent?.available != true
                  || workspace.selected.map(workspace.active.contains) == true)
            }
          }
        }.padding(14)
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in workspace.hydrateEnvironment() }
    .confirmationDialog(
      workspace.selectedAgent?.agent.isCustomACP == true
        ? "此 ACP 程序使用自身的本机工具权限，允许它执行本回合？" : "Allow this agent to edit the project for one turn?",
      isPresented: $confirmWrite
    ) {
      Button("Allow and send") {
        workspace.send()
        workspace.writeAccess = false
      }.accessibilityIdentifier("turn-confirm")
    }
    .sheet(item: Binding(get: { workspace.permission }, set: { _ in })) { request in
      VStack(alignment: .leading, spacing: 12) {
        Text("允许这次操作？").font(.headline)
        Text(request.agent.name + " · " + request.tool)
        Text(
          workspace.items.first(where: { $0.id == request.conversation })?.title
            ?? request.conversation
        )
        .font(.caption).foregroundStyle(.secondary)
        ScrollView([.vertical, .horizontal]) {
          Text(request.detail).font(.system(.body, design: .monospaced)).textSelection(.enabled)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        HStack {
          Spacer()
          Button("停止回合") {
            workspace.stop(request.runID)
          }
          Button("拒绝") { workspace.answer(request, allow: false) }.keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("approval-deny")
          Button("仅允许这一次") { workspace.answer(request, allow: true) }.accessibilityIdentifier(
            "approval-allow")
        }
      }.padding(18).frame(minWidth: 480, minHeight: 240)
        .interactiveDismissDisabled()
    }
    .alert(
      "Loom",
      isPresented: Binding(
        get: { workspace.error != nil }, set: { if !$0 { workspace.error = nil } })
    ) {
      Button("OK") { workspace.error = nil }
    } message: {
      Text(workspace.error ?? "")
    }
  }
  @ViewBuilder private func historySection(_ name: String, items: [Conversation]) -> some View {
    if !items.isEmpty {
      Section(name) {
        ForEach(items) { item in
          Button {
            workspace.select(item.id)
          } label: {
            Text(item.title.isEmpty ? "Untitled" : item.title)
              .lineLimit(2)
              .frame(maxWidth: .infinity, alignment: .leading)
              .contentShape(Rectangle())
              .foregroundStyle(item.id == workspace.selected ? Color.accentColor : .primary)
          }.buttonStyle(.plain).accessibilityIdentifier("conversation-" + item.id)
        }
      }
    }
  }

}
extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }
