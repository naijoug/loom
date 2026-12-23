import AppKit
import LoomCore
import SwiftUI

// Workspace is the App's single source of truth. One instance lives for the whole window
// and every page reads it. It polls loomd (through DaemonClient) every 0.5 s and republishes
// conversations, transcripts, approvals, statuses and the next-turn queue.
//
// This file holds the stored state, polling and page/conversation selection. The behaviour
// lives in extensions next to it:
//   Workspace+Timeline   transcript loading and live following of a running turn
//   Workspace+Sending    send, retry, stop and the daemon-hosted next-turn queue
//   Workspace+Attention  approvals, attention statuses, notifications and read marks
//   Workspace+Agents     local agents, login-shell environment and model choice
//   Workspace+Projects   projects, research sources and the @-reference file index
//   Workspace+Runtime    loomd version, switching to the bundled loomd after an update
//   Workspace+Conversations  rename, pin, archive, delete and search conversations
//   Workspace+Worktrees  worktrees and the branch each folder is on
//   Workspace+Bot        the resident Loom Bot: open, quick ask, save
//
// Swift has no "type-private across files", so state the extensions touch is internal.
// Views must not write those bookkeeping properties; only Workspace and its extensions do.

/// Top-level destinations of the single Loom window.
enum Page: Hashable { case conversations, plan, library, terminals, settings }

/// Source lines selected from a research report, shown in the source pane.
struct SourcePreview {
  let turn: String
  let citation: Citation?
  let title: String
  let text: String
  var changed = false
  var failed = false
}

@MainActor final class Workspace: ObservableObject {
  // MARK: Navigation

  @Published var page = Page.conversations
  @Published var sidebarVisible = true
  /// Research citation source shown in the side pane.
  @Published var source: SourcePreview?
  /// Terminal session shown on the terminal page; kept across page switches.
  @Published var terminal: String?
  /// Set by a failure card: the terminal page starts this agent's login, the settings page checks it.
  @Published var loginAgent: Agent?
  @Published var checkAgent: Agent?
  @Published var error: String?
  /// The product libraries and where the user is in them.
  let library = LibraryModel()
  let plan = PlanModel()
  /// The user's task list (see Workspace+Plan).
  @Published var tasks = [PlanTask]()
  /// The task an unsent new conversation will work on, by draft.
  @Published var taskDrafts = [String: String]()

  // MARK: Projects and conversations

  @Published var projects = [Project]()
  @Published var items = [Conversation]()
  @Published var kind = Kind.chat
  @Published var selected: String?
  @Published var project: String? {
    didSet { if project != oldValue { newAccess = .ask } }
  }
  /// Last project chosen in each kind, restored when switching between Chat and Research.
  private var chatProject: String?
  private var researchProject: String?
  /// Research starts on the chat's project the first time; after that "no project" is a choice.
  private var researchVisited = false
  /// The conversation each tab showed last, restored when switching back.
  private var chatSelection: String?
  private var researchSelection: String?
  /// Conversations with a send in flight from this window.
  @Published var active = Set<String>()
  /// Questions sent but not yet in the loaded history, so a new conversation shows its
  /// question right away instead of the empty page.
  @Published var starting = [String: String]()
  var item: Conversation? { items.first { $0.id == selected } }

  // MARK: Managing conversations (see Workspace+Conversations)

  /// Full-text search over titles, questions and answers; nil while the query is empty.
  @Published var matches: [ConversationMatch]?
  var searchTask: Task<Void, Never>?
  /// Conversations waiting for the rename dialog or the delete confirmation.
  @Published var renaming: Conversation?
  @Published var deleting: Conversation?
  /// Bumped to put the cursor in the sidebar's search field.
  @Published var searchRequest = 0
  /// A turn to scroll to and highlight, set when a search result opens.
  @Published var revealedTurn: String?
  var revealTask: Task<Void, Never>?
  /// A report section to scroll to, set from the contents list.
  @Published var revealedSection: ReportPlace?

  // MARK: Transcript (see Workspace+Timeline)

  @Published var timelines = [TurnSnapshot]()
  var turns: [Turn] { timelines.map(\.turn) }
  @Published var earlierMetrics: TurnMetrics?
  @Published var olderBoundary: String?
  @Published var loadingOlder = false
  @Published var recoveringTimeline = false
  var historyGeneration = 0
  var historyTask: Task<Void, Never>?
  var loadedConversation: String?
  var followingRun: String?
  var followTask: Task<Void, Never>?
  var legacyCursor = 0
  /// Per-session scroll/reading anchor preserved across switches without triggering global view refreshes.
  var readingAnchors = TranscriptAnchorStore()

  // MARK: Agents and models (see Workspace+Agents)

  @Published var localAgents = [LocalAgentSettings]()
  /// Model providers for the Loom Agent (empty for a loomd without `providers`).
  @Published var providers = [ModelProvider]()
  /// Resident bots (Loom Bot); empty for a loomd without `bot`.
  @Published var bots = [Bot]()
  @Published var settingsTab = SettingsTab.agents
  /// Loom Agent is the default; `chooseDefaultAgent` prefers one that can run right now.
  @Published var agent = Agent.loom {
    didSet { if agent != oldValue { newAccess = .ask } }
  }
  /// True once the user picked an agent, so the default never replaces that choice.
  var agentPicked = false
  @Published var model = ""
  @Published var modelChanges = [String: ChatModelChange]()
  /// Models each agent reported, loaded when the model picker first opens.
  @Published var modelLists = [Agent: [String]]()
  @Published var modelFailures = [Agent: String]()
  @Published var loadingModels = Set<Agent>()
  @Published var environmentWarning: String?
  var hydration: Task<Void, Never>?
  var generation = 0

  // MARK: Composer drafts and queue (see Workspace+Sending)

  @Published var drafts = [String: String]()
  /// Drafts whose send failed after the user typed something new; offered back one by one.
  @Published var unsent = [String: [String]]()
  @Published var focusRequest = 0
  /// How each draft's research question should be done (see Workspace+Research).
  @Published var briefs = [String: ResearchBrief]()
  var draftEdits = [String: UInt64]()
  @Published var queuedTurns = [QueuedTurn]()
  var queueTask: Task<Void, Never>?
  @Published var projectFiles: ProjectFileIndex?
  var fileIndexTask: Task<Void, Never>?
  var draftKey: String { selected ?? "new-\(kind.rawValue)-\(project ?? "none")" }
  var unsentMessage: String? { unsent[draftKey]?.first }
  var draft: String {
    get { drafts[draftKey, default: ""] }
    set {
      drafts[draftKey] = newValue
      draftEdits[draftKey, default: 0] += 1
    }
  }

  // MARK: Approvals and attention (see Workspace+Attention)

  /// Every approval waiting, for the menu bar and notifications.
  @Published var pending = [PermissionRequest]()
  /// What each conversation needs from the user, from loomd; empty when loomd predates it.
  @Published var statuses = [String: ConversationStatus]()
  let clientID = UUID().uuidString
  var approvalRevision = 0
  var statusRetry = false
  var statusBaseline = false

  // MARK: Access mode

  /// A new chat never inherits another conversation's authority.
  @Published var newAccess = AccessMode.ask
  @Published private var sessionAccess = [String: AccessMode]()
  let profile = ProcessInfo.processInfo.environment["LOOM_DATA_DIR"] ?? "default"
  /// Chat permission mode of the selected conversation; Research is always read-only.
  /// Full access lasts for this window only; a restart falls back to ask.
  var access: AccessMode {
    get {
      guard kind == .chat else { return .read }
      guard let selected else { return newAccess }
      if let mode = sessionAccess[selected] { return mode }
      if let bot = bot(for: selected) { return bot.access }
      let key = "chatAccess.\(profile).\(selected)"
      return UserDefaults.standard.string(forKey: key) == AccessMode.auto.rawValue ? .auto : .ask
    }
    set {
      guard kind == .chat, AccessMode.chat.contains(newValue) else { return }
      guard let selected else { newAccess = newValue; return }
      let restored: AccessMode = newValue == .full ? .ask : newValue
      UserDefaults.standard.set(restored.rawValue, forKey: "chatAccess.\(profile).\(selected)")
      sessionAccess[selected] = newValue
    }
  }
  func syncBotAccess(_ bot: Bot) {
    guard let conversation = bot.conversation else { return }
    sessionAccess[conversation] = bot.access
  }
  /// The mode a send uses: an agent without the chosen mode falls back to ask.
  func access(for agent: Agent) -> AccessMode { agent.supports(access) ? access : .ask }

  // MARK: Daemon connection and capabilities

  var db: DaemonClient?
  var connected = false
  /// Global loomd revision last applied; a change triggers `reload`.
  var revision = ""
  var polling = false
  private var timer: Timer?
  /// Features an older loomd may lack; each one is reported in `capabilities`.
  /// False once loomd reports it has no `attention` capability; the App then behaves as before.
  var attentionSupported = false
  var timelineSupported = false
  @Published private(set) var chatModelSupported = false
  @Published private(set) var chatRetrySupported = false
  /// loomd can remember "allow for this conversation" and record per-turn file changes.
  @Published private(set) var approveSessionSupported = false
  @Published private(set) var checkpointSupported = false
  @Published private(set) var chatQueueSupported = false
  /// loomd accepts `run.steer` (Loom Agent turns only).
  @Published private(set) var steerSupported = false
  @Published private(set) var botSupported = false
  /// loomd can rename, pin, archive, delete and search conversations.
  @Published private(set) var manageSupported = false
  /// loomd can undo a turn's files, show and commit uncommitted changes, and run checks.
  @Published private(set) var revertSupported = false
  @Published private(set) var projectChangesSupported = false
  @Published private(set) var checksSupported = false
  @Published private(set) var worktreesSupported = false
  @Published private(set) var librarySupported = false
  @Published private(set) var tasksSupported = false
  /// The branch each project folder is on, by path (see Workspace+Worktrees).
  @Published var heads = [String: GitHead]()
  @Published var worktreeDialog: WorktreeDialog?
  var readingHeads = false
  private var polls = 0
  /// Newest check run of each turn in the open conversation, and its project's settings.
  @Published var checkRuns = [CheckRun]()
  @Published var checkSettings: ProjectCheckSettings?
  var checksTask: Task<Void, Never>?
  /// Review comments not yet placed in the composer, by conversation.
  @Published var reviewComments = [String: [ReviewComment]]()
  /// loomd's version: nil until read, or for a loomd too old to report one.
  @Published var runtimeVersion: LoomVersion?
  @Published var runtimeInfoLoaded = false
  /// What an older loomd is still waiting for before it exits for the bundled one.
  @Published var runtimeUpgrade: [String: Int]?
  var runtimePID: Int32?
  var runtimeInstance = ""
  /// PATH from the login shell, for the command-line tool hint in Settings.
  @Published var shellPath: String?

  // MARK: Lifecycle and polling

  init() {
    do {
      db = try DaemonClient()
      hydrateEnvironment()
      refreshIfChanged()
    } catch { self.error = error.localizedDescription }
    timer = .scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.refreshIfChanged() }
    }
  }
  /// Polls loomd: capabilities, approvals, then a reload when the revision moved.
  func refreshIfChanged() {
    guard !polling, let db else { return }
    polling = true
    // Branches change outside Loom too; every 3 seconds is soon enough.
    if polls % 6 == 1 { refreshHeads() }
    polls += 1
    let client = clientID
    let approvalsAtStart = approvalRevision
    Task {
      defer { polling = false }
      do {
        let (server, pending) = try await Task.detached {
          (try db.revisionWithCapabilities(), try db.pending(client: client))
        }.value
        guard approvalsAtStart == approvalRevision else { return }
        let attention = server.capabilities.contains("attention")
        let retry = server.capabilities.contains("chatRetry")
        let chatModel = server.capabilities.contains("chatModel")
        let timeline = server.capabilities.contains("chatTimeline")
        let queue = server.capabilities.contains("chatQueue")
        let session = server.capabilities.contains("approveSession")
        let checkpoint = server.capabilities.contains("checkpoint")
        if session != approveSessionSupported { approveSessionSupported = session }
        if checkpoint != checkpointSupported { checkpointSupported = checkpoint }
        let steer = server.capabilities.contains("steer")
        if steer != steerSupported { steerSupported = steer }
        let manage = server.capabilities.contains("conversationManage")
        if manage != manageSupported { manageSupported = manage }
        let revert = server.capabilities.contains("revert")
        if revert != revertSupported { revertSupported = revert }
        let changesSupported = server.capabilities.contains("projectChanges")
        if changesSupported != projectChangesSupported { projectChangesSupported = changesSupported }
        let checks = server.capabilities.contains("projectChecks")
        if checks != checksSupported {
          checksSupported = checks
          refreshChecks()
        }
        let worktrees = server.capabilities.contains("worktrees")
        if worktrees != worktreesSupported { worktreesSupported = worktrees }
        let library = server.capabilities.contains("library")
        if library != librarySupported { librarySupported = library }
        let tasks = server.capabilities.contains("tasks")
        if tasks != tasksSupported { tasksSupported = tasks }
        let bot = server.capabilities.contains("bot")
        if bot != botSupported {
          botSupported = bot
          refreshBots()
        }
        let capabilitiesChanged = !connected || attention != attentionSupported
          || retry != chatRetrySupported || chatModel != chatModelSupported
          || timeline != timelineSupported || queue != chatQueueSupported
        // The revision starts with loomd's instance ID. A new instance (first connection, or
        // the bundled loomd started after an update) may have another version.
        let instance = String(server.revision.prefix(36))
        if instance != runtimeInstance {
          runtimeInstance = instance
          checkRuntime(restartable: server.capabilities.contains("restartWhenIdle"))
        }
        if capabilitiesChanged {
          attentionSupported = attention
          chatRetrySupported = retry
          chatModelSupported = chatModel
          timelineSupported = timeline
          chatQueueSupported = queue
          if !queue { queuedTurns = [] }
          if !attention {
            statuses = [:]
            statusBaseline = false
            statusRetry = false
            AttentionCenter.shared.badge(0)
          }
        }
        connected = true
        let changed = pending.map(\.id) != self.pending.map(\.id)
        if changed {
          self.pending = pending
          AttentionCenter.shared.withdraw(keeping: pending)
        }
        if !capabilitiesChanged, followingRun != nil, server.revision != revision {
          // Text deltas advance the global revision as well. Only refresh the list
          // when something besides the current stream actually changed.
          let old = statuses
          refreshStatuses()
          if statuses != old { items = try db.conversations(kind) }
          if chatQueueSupported { refreshQueue() }
          refreshChecks()
          revision = server.revision
        } else if server.revision != revision || capabilitiesChanged {
          reload(force: capabilitiesChanged)
          refreshAgents()
        } else if changed || statusRetry {
          refreshStatuses()
        } else {
          markVisibleRead()
        }
      } catch {
        connected = false
        self.error = error.localizedDescription
      }
    }
  }

  /// Reloads projects, the conversation list and statuses, and the transcript if it is stale.
  func reload(force: Bool = false) {
    guard let db else { return }
    do {
      revision = try db.revision()
      projects = try db.projects()
      items = try db.conversations(kind)
      if project == nil && kind == .chat { project = defaultProject }
      // Deleted elsewhere, e.g. with `loom chat delete`.
      if manageSupported, let selected, !items.contains(where: { $0.id == selected }) { forget(selected) }
      refreshStatuses()
      refreshTasks()
      guard let selected else {
        queuedTurns = []
        refreshChecks()
        refreshProjectFiles()
        return
      }
      refreshQueue()
      refreshChecks()
      refreshProjectFiles()
      let status = statuses[selected]
      if force || !timelineSupported || recoveringTimeline || loadedConversation != selected
        || status?.lastTurn != turns.last?.id || status?.lastStatus != turns.last?.status {
        if historyTask == nil || force { loadHistory() }
      }
    } catch { self.error = error.localizedDescription }
  }

  // MARK: Selection

  /// Opens a conversation (nil = a new one) on the conversations page.
  func select(_ id: String?) {
    page = .conversations
    if id != selected {
      source = nil
      resetHistory()
      newAccess = .ask
    }
    selected = id
    reload()
  }
  func newConversation() {
    // A bot's workspace is not a project to start chats in.
    if let item, bot(for: item.id) == nil { project = item.project }
    newAccess = .ask
    select(nil)
  }
  /// Switches between Chat and Research, keeping each kind's project.
  /// Clicking the open tab again starts a new conversation; coming back from Terminal,
  /// Settings or the other tab reopens the conversation that tab showed last.
  func change(_ newKind: Kind) {
    let returning = page != .conversations
    page = .conversations
    guard newKind != kind else {
      if !returning { newConversation() }
      return
    }
    if kind == .chat {
      chatProject = project
      chatSelection = selected
    } else {
      researchProject = project
      researchVisited = true
      researchSelection = selected
    }
    kind = newKind
    project = newKind == .chat || !researchVisited ? chatProject : researchProject
    newAccess = .ask
    chooseDefaultAgent()
    select(newKind == .chat ? chatSelection : researchSelection)
  }
  /// Drops everything kept for a deleted conversation and leaves it if it is open.
  func forget(_ id: String) {
    drafts[id] = nil
    unsent[id] = nil
    reviewComments[id] = nil
    modelChanges[id] = nil
    sessionAccess[id] = nil
    UserDefaults.standard.removeObject(forKey: "chatAccess.\(profile).\(id)")
    if chatSelection == id { chatSelection = nil }
    if researchSelection == id { researchSelection = nil }
    items.removeAll { $0.id == id }
    guard selected == id else { return }
    source = nil
    resetHistory()
    newAccess = .ask
    selected = nil
  }
}
