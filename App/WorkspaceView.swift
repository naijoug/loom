import LoomCore
import SwiftUI

struct WorkspaceView: View {
  @ObservedObject var workspace: Workspace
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
                c.agent.rawValue + " · "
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
            Picker("Agent", selection: $workspace.agent) {
              ForEach(Agent.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Button {
              let agent = workspace.agent
              Task {
                do {
                  workspace.error =
                    try await Task.detached { try agent.diagnose() }.value
                    + "\nProtocol handshake succeeded."
                } catch { workspace.error = error.localizedDescription }
              }
            } label: {
              Image(systemName: "stethoscope")
            }.help("Check agent connection")
            TextField("Default model", text: $workspace.model).frame(maxWidth: 140)
          }.padding(.horizontal, 20).padding(.bottom, 12)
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
              Toggle("Allow project edits this turn", isOn: $workspace.writeAccess).toggleStyle(
                .checkbox)
            } else {
              Label("Read-only", systemImage: "lock").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if workspace.selected.map(workspace.active.contains) == true {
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
                  || workspace.turns.last?.status == "running")
            }
          }
        }.padding(14)
      }
    }
    .confirmationDialog(
      "Allow this agent to edit the project for one turn?", isPresented: $confirmWrite
    ) {
      Button("Allow and send") {
        workspace.send()
        workspace.writeAccess = false
      }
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
              .foregroundStyle(item.id == workspace.selected ? Color.accentColor : .primary)
          }.buttonStyle(.plain).accessibilityIdentifier("conversation-" + item.id)
        }
      }
    }
  }

}
extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }
