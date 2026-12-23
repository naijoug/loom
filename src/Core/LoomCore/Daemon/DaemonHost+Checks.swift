import Foundation

/// Runs a project's checks and, when the user turned it on, closes the loop after a turn: check
/// what the agent changed and hand a failure back to it, a limited number of times in a row.

/// Checks in progress. Output is kept here and written to the database when a step ends.
final class LiveChecks: @unchecked Sendable {
  private let lock = NSLock()
  private var runs = [String: CheckRun]()
  private var output = [String: Data]()

  func run(_ id: String) -> CheckRun? {
    lock.withLock {
      guard var run = runs[id] else { return nil }
      if let step = run.steps.firstIndex(where: { $0.state == "running" }), let data = output[id] {
        run.steps[step].output = Self.text(data)
      }
      return run
    }
  }
  func set(_ run: CheckRun) { lock.withLock { runs[run.id] = run; output[run.id] = nil } }
  func append(_ id: String, _ chunk: Data) {
    lock.withLock {
      output[id, default: Data()].append(chunk)
      // Trim in large steps, so a chatty command does not copy the tail for every chunk.
      if output[id]!.count > ProjectCheckRules.outputLimit * 4 {
        output[id] = Data(output[id]!.suffix(ProjectCheckRules.outputLimit))
      }
    }
  }
  func remove(_ id: String) { lock.withLock { runs[id] = nil; output[id] = nil } }

  /// The end of the output as plain text: no colors, and only the last state of a progress line.
  static func text(_ data: Data) -> String {
    var tail = data.suffix(ProjectCheckRules.outputLimit)
    if tail.count < data.count { tail = tail.drop { $0 != 10 }.dropFirst() }
    return String(decoding: tail, as: UTF8.self)
      .replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[ -/]*[@-~]", with: "", options: .regularExpression)
      .replacingOccurrences(of: "\r\n", with: "\n")
      .split(separator: "\n", omittingEmptySubsequences: false)
      .map { $0.split(separator: "\r").last.map(String.init) ?? "" }
      .joined(separator: "\n")
  }
}

/// A check run loomd is executing. Guarded by `commands`.
struct ActiveCheck {
  /// What an automatic run needs to ask for a fix.
  struct Fix {
    let round: Int
    let access: AccessMode
  }
  let project: String
  let conversation: String?
  let cancellation = Cancellation()
  let fix: Fix?
}

extension DaemonHost {
  static let checkTimeout: TimeInterval = 1800

  /// The caller holds `commands`. `fix` marks an automatic run.
  func startChecks(
    project: String, conversation: String?, turn: String?, fix: ActiveCheck.Fix?, env: LaunchEnvironment?
  ) throws -> CheckRun {
    guard !checks.values.contains(where: { $0.project == project }) else {
      throw LoomError("这个项目的检查正在运行。")
    }
    let settings = try db.checkSettings(project)
    guard !settings.checks.isEmpty else { throw LoomError("还没有为这个项目设置检查命令。") }
    let directory = try db.projectDirectory(project)
    let run = CheckRun(
      id: UUID().uuidString, project: project, conversation: conversation, turn: turn,
      state: "running", auto: fix != nil,
      steps: settings.checks.map { .init(name: $0.name, command: $0.command, state: "waiting", output: "") },
      started: Date().timeIntervalSince1970)
    try db.saveCheckRun(run)
    live.set(run)
    let active = ActiveCheck(project: project, conversation: conversation, fix: fix)
    checks[run.id] = active
    let known = conversation.flatMap { lastEnvironment[$0] }
    let environment = (env ?? known ?? latestEnvironment ?? db.environment).forCommands(in: directory)
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      let done = execute(run, cancellation: active.cancellation, directory: directory, environment: environment)
      finish(done, active)
    }
    return run
  }

  private func execute(
    _ start: CheckRun, cancellation: Cancellation, directory: URL, environment: [String: String]
  ) -> CheckRun {
    var run = start
    for i in run.steps.indices {
      if cancellation.isCancelled || run.failure != nil {
        run.steps[i].state = "skipped"
        continue
      }
      run.steps[i].state = "running"
      live.set(run)
      let began = ProcessInfo.processInfo.systemUptime
      var output = Data()
      do {
        let command = Command(
          program: URL(fileURLWithPath: "/bin/zsh"), arguments: ["-c", run.steps[i].command],
          directory: directory, environment: environment, merged: true)
        let result = try command.run(
          timeout: Self.checkTimeout, cancellation: cancellation, reapGroup: true
        ) { chunk in
          output.append(chunk)
          if output.count > 1 << 20 { output = Data(output.suffix(ProjectCheckRules.outputLimit * 2)) }
          self.live.append(run.id, chunk)
        }
        run.steps[i].exit = Int(result.status)
        run.steps[i].state = result.cancelled ? "stopped" : result.timedOut ? "timedOut"
          : result.status == 0 ? "passed" : "failed"
      } catch {
        output.append(Data(error.localizedDescription.utf8))
        run.steps[i].state = "failed"
      }
      run.steps[i].seconds = ProcessInfo.processInfo.systemUptime - began
      run.steps[i].output = LiveChecks.text(output)
      live.set(run)
      try? db.saveCheckRun(run)
    }
    run.state = run.failure != nil ? "failed" : cancellation.isCancelled ? "stopped" : "passed"
    run.finished = Date().timeIntervalSince1970
    return run
  }

  private func finish(_ finished: CheckRun, _ active: ActiveCheck) {
    var run = finished
    commands.withLock {
      checks[run.id] = nil
      var next = false
      if let fix = active.fix, let conversation = active.conversation, let failure = run.failure {
        do {
          (run.note, next) = try handBack(failure, fix: fix, conversation: conversation, project: run.project)
        } catch { run.note = "没有交给 Agent：" + error.localizedDescription }
      }
      try? db.saveCheckRun(run)
      live.remove(run.id)
      if next, let conversation = active.conversation { scheduleNextQueuedTurn(conversation) }
    }
  }

  /// Asks the agent to fix a failure, unless the user has moved on or the limit is reached.
  private func handBack(
    _ failure: CheckRun.Step, fix: ActiveCheck.Fix, conversation: String, project: String
  ) throws -> (note: String?, queued: Bool) {
    let settings = try db.checkSettings(project)
    guard settings.auto, conversationRuns[conversation] == nil, !restart.closing,
      try db.queuedTurns(conversation).isEmpty
    else { return (nil, false) }
    guard fix.round < settings.rounds else {
      return ("已连续自动修复 \(fix.round) 次仍未通过，等你处理", false)
    }
    try db.enqueueTurn(
      conversation, question: ProjectCheckRules.fixPrompt(failure),
      request: "\(ProjectCheckRules.fixPrefix)\(fix.round + 1):\(UUID().uuidString)", access: fix.access)
    return ("已交给 Agent 修复（第 \(fix.round + 1) 次，最多 \(settings.rounds) 次）", true)
  }

  /// After a completed turn. True when checks started; the queue then waits for their result.
  func startAutomaticChecks(conversation: String, run: String, request: String, access: AccessMode) -> Bool {
    commands.withLock {
      guard access.writable, conversationRuns[conversation] == nil, !restart.closing,
        let c = try? db.conversation(conversation), c.kind == .chat, let project = c.project,
        let settings = try? db.checkSettings(project), settings.auto,
        let files = try? db.rows("SELECT files FROM checkpoints WHERE turn=?", [run]).first?[0],
        files != "0",
        // Messages the user already queued come first; the last of them is checked instead.
        (try? db.queuedTurns(conversation).isEmpty) == true,
        // Another turn is still editing the same files.
        (try? db.projectBusy(c)) == false
      else { return false }
      let fix = ActiveCheck.Fix(round: ProjectCheckRules.round(of: request), access: access)
      return (try? startChecks(
        project: project, conversation: conversation, turn: run, fix: fix, env: nil)) != nil
    }
  }

  /// A new turn makes the result of a running automatic check meaningless. Holds `commands`.
  func cancelAutomaticChecks(_ conversation: String) {
    for check in checks.values where check.fix != nil && check.conversation == conversation {
      check.cancellation.cancel()
    }
  }
}
