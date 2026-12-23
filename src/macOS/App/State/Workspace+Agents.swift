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

  /// The provider the Loom Agent uses here: the conversation's, the one picked for a new
  /// chat, the Loom Agent default, then the first provider with a model.
  var loomProvider: ModelProvider? {
    let value = item.map { $0.agent == .loom ? $0.model : nil }
      ?? (model.isEmpty ? localAgents.first { $0.agent == .loom }?.model : model)
    if let id = value.flatMap(ProviderModel.init)?.provider,
      let p = providers.first(where: { $0.id == id })
    {
      return p
    }
    return providers.first { firstModel(of: $0) != nil }
  }

  /// A provider's default model, else its first listed one, else one loomd reported for it.
  func firstModel(of p: ModelProvider) -> String? {
    p.defaultModel ?? p.models.first
      ?? modelLists[.loom]?.lazy.compactMap(ProviderModel.init).first { $0.provider == p.id }?.model
  }

  /// Open the Settings page on a tab.
  func openSettings(_ tab: SettingsTab) {
    settingsTab = tab
    page = .settings
  }

  /// `provider/model` reads as "Provider name · model" for the Loom Agent.
  func displayModel(_ value: String, agent: Agent) -> String {
    guard agent == .loom, let ref = ProviderModel(value) else { return value }
    let name = providers.first { $0.id == ref.provider }?.name ?? ref.provider
    return name + " · " + ref.model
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

  private var lastAgentKey: String { "lastAgent." + profile }

  /// The user picked who works in the next conversation.
  func pick(_ agent: Agent, model: String = "") {
    agentPicked = true
    self.agent = agent
    self.model = model
  }

  /// The agent a new conversation used becomes the default for the next one.
  func rememberAgent(_ agent: Agent) {
    UserDefaults.standard.set(agent.rawValue, forKey: lastAgentKey)
  }

  /// Until the user picks one: the agent used last, else Loom Agent, else the first installed one,
  /// taking only agents that can run now. With none available, the first listed one.
  func chooseDefaultAgent() {
    let listed = composers.contains { $0.agent == agent }
    if agentPicked && listed { return }
    let ready = composers.filter(\.available).map(\.agent)
    let last = UserDefaults.standard.string(forKey: lastAgentKey).flatMap(Agent.init(rawValue:))
    let choice = [last, .loom].compactMap { $0 }.first(where: ready.contains) ?? ready.first
      ?? (listed ? agent : composers.first?.agent)
    guard let choice, choice != agent else { return }
    agent = choice
    model = ""
  }

  func refreshAgents() {
    guard connected, let db else { return }
    do {
      let settings = try db.localAgents()
      if settings != localAgents { localAgents = settings }
      let found = (try? db.providers()) ?? []
      if found != providers { providers = found }
      refreshBots()
      chooseDefaultAgent()
    } catch { self.error = error.localizedDescription }
  }
}
