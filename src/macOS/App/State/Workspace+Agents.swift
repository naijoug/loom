import AppKit
import LoomCore
import SwiftUI

/// Local agents and models: login-shell environment, agent settings from loomd,
/// model lists for the picker, and pending model switches for a chat.

extension Workspace {
  var canPickChatModel: Bool {
    chatModelSupported && item?.kind == .chat && item?.agent.isCustomACP == false
  }

  var pendingModel: ChatModelChange? { selected.flatMap { modelChanges[$0] } }

  var modelBusy: Bool { turns.last?.status == "running" || selected.map(active.contains) == true }

  func chooseModel(_ name: String?, for conversation: String?) {
    guard conversation == selected else { return }
    guard let conversation else { model = name ?? ""; return }
    guard let item, canPickChatModel, !modelBusy else { return }
    modelChanges[conversation] = name != nil && name == item.model
      ? nil : ChatModelChange(expected: item.model, target: name)
  }

  func cancelModelChange() {
    if let selected, !modelBusy { modelChanges[selected] = nil }
  }

  var availableAgents: [LocalAgentSettings] { localAgents.filter(\.available) }

  /// Agents the composer offers. An enabled Loom Agent stays listed before a provider exists,
  /// so the default choice can point the user at setup instead of disappearing.
  var composers: [LocalAgentSettings] {
    localAgents.filter {
      ($0.available || ($0.agent == .loom && $0.enabled)) && (kind == .chat || !$0.agent.isCustomACP)
    }
  }

  var loomNeedsProvider: Bool {
    agent == .loom && item == nil
      && localAgents.first(where: { $0.agent == .loom }).map { $0.enabled && !$0.available } == true
  }

  /// Terminals launch installed CLIs; the Loom Agent and ACP launchers have no TUI.
  var terminalAgents: [LocalAgentSettings] {
    availableAgents.filter { !$0.agent.isCustomACP && $0.agent != .loom }
  }

  var selectedAgent: LocalAgentSettings? {
    if item == nil && kind == .research && agent.isCustomACP { return nil }
    return localAgents.first { $0.agent == (item?.agent ?? agent) }
  }

  func hydrateEnvironment(refresh: Bool = false) {
    generation += 1
    let token = generation
    hydration = Task {
      let snapshot = await ShellEnvironment.shared.snapshot(refresh: refresh)
      guard generation == token else { return }
      db?.useEnvironment(snapshot)
      environmentWarning = snapshot.warning
      shellPath = snapshot.path
      refreshAgents()
    }
  }

  func loadModels(_ agent: Agent, refresh: Bool = false) {
    guard let db, !loadingModels.contains(agent), refresh || modelLists[agent] == nil else { return }
    loadingModels.insert(agent)
    modelFailures[agent] = nil
    Task {
      await hydration?.value
      do {
        modelLists[agent] = try await Task.detached { try db.models(agent) }.value
      } catch {
        modelFailures[agent] = error.localizedDescription
      }
      loadingModels.remove(agent)
    }
  }

  func readySettings(_ agent: Agent) async throws -> LocalAgentSettings {
    await hydration?.value
    guard let db else { throw LoomError("资料库不可用。") }
    db.useEnvironment(await ShellEnvironment.shared.snapshot())
    return try db.agentSettings(agent)
  }

  func refreshAgents() {
    guard connected, let db else { return }
    do {
      let settings = try db.localAgents()
      if settings != localAgents { localAgents = settings }
      if !composers.contains(where: { $0.agent == agent }), let first = composers.first {
        agent = first.agent
        model = ""
      }
    } catch { self.error = error.localizedDescription }
  }
}
