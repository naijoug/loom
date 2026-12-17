import Darwin
import Foundation

/// The Loom Agent's tools, after pi's minimal set: Read, LS and Grep always; Edit, Write and
/// Bash only in writable Chat turns. Names and argument shapes follow Claude Code so approval
/// cards, session scopes and tool rows render them without special cases.
struct LoomTools {
  let root: URL
  let access: AccessMode
  let environment: [String: String]
  let cancellation: Cancellation
  let deadline: TimeInterval
  /// Extra folders Read, LS and Grep may open (skills); writes stay inside the project.
  var readRoots: [URL] = []

  static let outputLimit = 30_000

  var writable: Bool { access.writable }

  var specs: [ToolSpec] {
    var specs = [
      ToolSpec(
        name: "Read",
        description:
          "Read a text file. Returns numbered lines. Use offset/limit (1-based line numbers) for large files.",
        parameters: schema(
          ["file_path": string("Path relative to the project, or absolute inside it"),
           "offset": integer("First line to read, 1-based"),
           "limit": integer("Maximum number of lines (default 2000)")],
          required: ["file_path"])),
      ToolSpec(
        name: "LS", description: "List a directory's entries. Directories end with /.",
        parameters: schema(["path": string("Directory, default the project root")], required: [])),
      ToolSpec(
        name: "Grep",
        description:
          "Search file contents with an extended regular expression. Returns file:line:text matches.",
        parameters: schema(
          ["pattern": string("Extended regular expression"),
           "path": string("File or directory to search, default the project root"),
           "glob": string("Only files whose name matches, e.g. *.swift")],
          required: ["pattern"])),
    ]
    if writable {
      specs += [
        ToolSpec(
          name: "Edit",
          description:
            "Replace exact text in a file. old_string must match exactly once unless replace_all is true. Read the file first.",
          parameters: schema(
            ["file_path": string("File to edit"), "old_string": string("Exact text to replace"),
             "new_string": string("Replacement text"),
             "replace_all": ["type": "boolean", "description": "Replace every occurrence"]],
            required: ["file_path", "old_string", "new_string"])),
        ToolSpec(
          name: "Write", description: "Create or overwrite a file with the given content.",
          parameters: schema(
            ["file_path": string("File to write"), "content": string("Full file content")],
            required: ["file_path", "content"])),
        ToolSpec(
          name: "Bash",
          description:
            "Run a shell command in the project directory with zsh. Returns stdout, stderr and the exit code.",
          parameters: schema(
            ["command": string("Command to run"),
             "timeout": integer("Seconds before the command is stopped (default 120, max 600)")],
            required: ["command"])),
      ]
    }
    return specs
  }

  private func schema(_ properties: JSON, required: [String]) -> JSON {
    ["type": "object", "properties": properties, "required": required]
  }
  private func string(_ d: String) -> JSON { ["type": "string", "description": d] }
  private func integer(_ d: String) -> JSON { ["type": "integer", "description": d] }

  /// Whether the tool changes files or runs programs, and so needs the user's approval in Ask.
  static func needsApproval(_ name: String) -> Bool { ["Edit", "Write", "Bash"].contains(name) }

  // MARK: Paths

  /// Resolve a model-supplied path inside the project. Full access may leave the project.
  func resolve(_ raw: String?, reading: Bool = false) throws -> URL {
    let value = (raw ?? ".").trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty, !value.contains("\0") else { throw LoomError("Missing path") }
    let expanded = (value as NSString).expandingTildeInPath
    let url =
      expanded.hasPrefix("/")
      ? URL(fileURLWithPath: expanded) : root.appendingPathComponent(expanded)
    let target = url.standardizedFileURL.resolvingSymlinksInPath()
    if access == .full { return target }
    let base = root.standardizedFileURL.resolvingSymlinksInPath().path
    func inside(_ base: String) -> Bool { target.path == base || target.path.hasPrefix(base + "/") }
    if inside(base) { return target }
    if reading, readRoots.contains(where: { inside($0.standardizedFileURL.resolvingSymlinksInPath().path) }) {
      return target
    }
    throw LoomError("Path is outside the project: \(value)")
  }

  func display(_ url: URL) -> String {
    let base = root.standardizedFileURL.resolvingSymlinksInPath().path
    if url.path == base { return "." }
    return url.path.hasPrefix(base + "/") ? String(url.path.dropFirst(base.count + 1)) : url.path
  }

  // MARK: Execution

  struct Result {
    var text: String
    var isError = false
    var exitCode: Int? = nil
    var stdout: String? = nil
    var changes: String? = nil
  }

  func run(_ name: String, _ args: JSON) throws -> Result {
    switch name {
    case "Read": return try read(args)
    case "LS": return try list(args)
    case "Grep": return try grep(args)
    case "Edit" where writable: return try edit(args)
    case "Write" where writable: return try write(args)
    case "Bash" where writable: return try bash(args)
    default: return Result(text: "Unknown or unavailable tool: \(name)", isError: true)
    }
  }

  private func read(_ args: JSON) throws -> Result {
    let url = try resolve(args["file_path"] as? String, reading: true)
    let data = try Data(contentsOf: url)
    guard data.count <= 8 * 1024 * 1024 else { return Result(text: "File is larger than 8 MiB", isError: true) }
    guard !data.prefix(8192).contains(0) else { return Result(text: "Binary file", isError: true) }
    let lines = String(decoding: data, as: UTF8.self).components(separatedBy: "\n")
    let offset = max(1, args["offset"] as? Int ?? 1)
    let limit = min(max(1, args["limit"] as? Int ?? 2000), 4000)
    guard offset <= max(lines.count, 1) else {
      return Result(text: "offset \(offset) is past the end (\(lines.count) lines)", isError: true)
    }
    var out = ""
    var next = offset - 1 + limit
    for (i, line) in lines.enumerated().dropFirst(offset - 1).prefix(limit) {
      out += String(format: "%6d\t", i + 1) + String(line.prefix(2000)) + "\n"
      if out.utf8.count > Self.outputLimit * 4 {
        next = i + 1
        break
      }
    }
    if next < lines.count {
      out += "… \(lines.count - next) more lines, continue with offset \(next + 1)\n"
    }
    return Result(text: out.isEmpty ? "(empty file)" : out)
  }

  private func list(_ args: JSON) throws -> Result {
    let url = try resolve(args["path"] as? String, reading: true)
    let names = try FileManager.default.contentsOfDirectory(atPath: url.path).sorted()
    let entries = names.prefix(1000).map { name -> String in
      var dir: ObjCBool = false
      FileManager.default.fileExists(atPath: url.appendingPathComponent(name).path, isDirectory: &dir)
      return dir.boolValue ? name + "/" : name
    }
    let more = names.count > 1000 ? "\n… \(names.count - 1000) more" : ""
    return Result(text: entries.isEmpty ? "(empty directory)" : entries.joined(separator: "\n") + more)
  }

  private func grep(_ args: JSON) throws -> Result {
    guard let pattern = args["pattern"] as? String, !pattern.isEmpty, pattern.utf8.count <= 1000
    else { return Result(text: "Missing pattern", isError: true) }
    let url = try resolve(args["path"] as? String, reading: true)
    var arguments = [
      "-rnIE", "--exclude-dir=.git", "--exclude-dir=node_modules", "--exclude-dir=.build",
    ]
    if let glob = args["glob"] as? String, !glob.isEmpty { arguments.append("--include=" + glob) }
    arguments += ["-e", pattern, "--", display(url)]
    let r = try execute(URL(fileURLWithPath: "/usr/bin/grep"), arguments, timeout: 30)
    if r.status == 1 { return Result(text: "No matches") }
    if r.status != 0 { return Result(text: r.stderr.isEmpty ? "grep failed" : r.stderr, isError: true) }
    let lines = r.stdout.split(separator: "\n", omittingEmptySubsequences: true)
    var out = lines.prefix(300).map { String($0.prefix(400)) }.joined(separator: "\n")
    if lines.count > 300 { out += "\n… \(lines.count - 300) more matches; narrow the pattern or path" }
    return Result(text: out)
  }

  private func edit(_ args: JSON) throws -> Result {
    let url = try resolve(args["file_path"] as? String)
    guard let old = args["old_string"] as? String, let new = args["new_string"] as? String else {
      return Result(text: "old_string and new_string are required", isError: true)
    }
    guard !old.isEmpty, old != new else {
      return Result(text: "old_string must be non-empty and differ from new_string", isError: true)
    }
    let text = try String(contentsOf: url, encoding: .utf8)
    let count = text.components(separatedBy: old).count - 1
    let all = args["replace_all"] as? Bool == true
    guard count > 0 else { return Result(text: "old_string was not found in \(display(url))", isError: true) }
    guard count == 1 || all else {
      return Result(
        text: "old_string matches \(count) places; add surrounding context or set replace_all",
        isError: true)
    }
    let updated =
      all
      ? text.replacingOccurrences(of: old, with: new)
      : text.replacingCharacters(in: text.range(of: old)!, with: new)
    try updated.write(to: url, atomically: true, encoding: .utf8)
    let removed = old.components(separatedBy: "\n").count * (all ? count : 1)
    let added = new.components(separatedBy: "\n").count * (all ? count : 1)
    return Result(
      text: "Edited \(display(url)) (\(all ? count : 1) replacement\(count > 1 && all ? "s" : ""))",
      changes: "1 个文件 · +\(added) −\(removed)")
  }

  private func write(_ args: JSON) throws -> Result {
    let url = try resolve(args["file_path"] as? String)
    guard let content = args["content"] as? String else {
      return Result(text: "content is required", isError: true)
    }
    let existed = FileManager.default.fileExists(atPath: url.path)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try content.write(to: url, atomically: true, encoding: .utf8)
    let lines = content.isEmpty ? 0 : content.components(separatedBy: "\n").count
    return Result(
      text: (existed ? "Overwrote " : "Created ") + display(url) + " (\(lines) lines)",
      changes: "1 个文件 · +\(lines) −0")
  }

  private func bash(_ args: JSON) throws -> Result {
    guard let command = args["command"] as? String, !command.isEmpty, command.utf8.count <= 16_384
    else { return Result(text: "Missing command", isError: true) }
    let timeout = TimeInterval(min(max(args["timeout"] as? Int ?? 120, 1), 600))
    let r = try execute(URL(fileURLWithPath: "/bin/zsh"), ["-c", command], timeout: timeout)
    var text = ""
    if !r.stdout.isEmpty { text += r.stdout }
    if !r.stderr.isEmpty { text += (text.isEmpty ? "" : "\n") + "[stderr]\n" + r.stderr }
    if r.timedOut { text += "\n[stopped after \(Int(timeout))s]" }
    text += "\n[exit code \(r.status)]"
    return Result(
      text: text, isError: r.status != 0, exitCode: Int(r.status),
      stdout: String(r.stdout.prefix(4096)))
  }

  struct ProcessResult {
    var stdout = "", stderr = ""
    var status: Int32 = 0
    var timedOut = false
  }

  /// Run a program without a shell of our own in its own process group; stops on cancellation,
  /// the turn deadline or `timeout`, drains non-blockingly, and keeps head+tail of large outputs.
  func execute(_ program: URL, _ arguments: [String], timeout: TimeInterval) throws -> ProcessResult
  {
    var outPipe: [Int32] = [-1, -1]
    var errPipe: [Int32] = [-1, -1]
    guard pipe(&outPipe) == 0 else { throw LoomError("Failed to create stdout pipe (errno \(errno))") }
    guard pipe(&errPipe) == 0 else {
      close(outPipe[0]); close(outPipe[1])
      throw LoomError("Failed to create stderr pipe (errno \(errno))")
    }
    var outReadClosed = false, errReadClosed = false
    defer {
      if !outReadClosed, outPipe[0] >= 0 { close(outPipe[0]) }
      if !errReadClosed, errPipe[0] >= 0 { close(errPipe[0]) }
    }

    var actions: posix_spawn_file_actions_t?
    posix_spawn_file_actions_init(&actions)
    defer { posix_spawn_file_actions_destroy(&actions) }
    posix_spawn_file_actions_addchdir_np(&actions, root.path)
    posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
    posix_spawn_file_actions_adddup2(&actions, outPipe[1], STDOUT_FILENO)
    posix_spawn_file_actions_adddup2(&actions, errPipe[1], STDERR_FILENO)
    posix_spawn_file_actions_addclose(&actions, outPipe[0])
    posix_spawn_file_actions_addclose(&actions, outPipe[1])
    posix_spawn_file_actions_addclose(&actions, errPipe[0])
    posix_spawn_file_actions_addclose(&actions, errPipe[1])

    var attr: posix_spawnattr_t?
    posix_spawnattr_init(&attr)
    defer { posix_spawnattr_destroy(&attr) }
    posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETPGROUP))
    posix_spawnattr_setpgroup(&attr, 0)

    let argvStrings = [program.path] + arguments
    let envStrings = environment.map { "\($0.key)=\($0.value)" }
    var argv: [UnsafeMutablePointer<CChar>?] = argvStrings.map { strdup($0) } + [nil]
    var envp: [UnsafeMutablePointer<CChar>?] = envStrings.map { strdup($0) } + [nil]
    defer {
      for ptr in argv { free(ptr) }
      for ptr in envp { free(ptr) }
    }

    var pid: pid_t = 0
    let spawnErr = posix_spawn(&pid, program.path, &actions, &attr, &argv, &envp)
    close(outPipe[1]); outPipe[1] = -1
    close(errPipe[1]); errPipe[1] = -1
    guard spawnErr == 0 else {
      throw LoomError("Failed to launch \(program.path): \(String(cString: strerror(spawnErr)))")
    }

    _ = fcntl(outPipe[0], F_SETFL, fcntl(outPipe[0], F_GETFL) | O_NONBLOCK)
    _ = fcntl(errPipe[0], F_SETFL, fcntl(errPipe[0], F_GETFL) | O_NONBLOCK)

    var stdout = Data(), stderr = Data()
    var scratch = [UInt8](repeating: 0, count: 16_384)
    func drain(_ fd: Int32, into data: inout Data, limit: Int, closed: inout Bool) {
      guard !closed else { return }
      for _ in 0..<64 {
        let n = Darwin.read(fd, &scratch, scratch.count)
        if n > 0 {
          if data.count < limit {
            data.append(contentsOf: scratch.prefix(min(n, limit - data.count)))
          }
        } else if n == 0 {
          close(fd)
          closed = true
          return
        } else {
          if errno == EINTR { continue }
          if errno == EAGAIN || errno == EWOULDBLOCK { return }
          close(fd)
          closed = true
          return
        }
      }
    }

    func pollPipes(ms: Int32) {
      var fds = [pollfd]()
      if !outReadClosed { fds.append(pollfd(fd: outPipe[0], events: Int16(POLLIN), revents: 0)) }
      if !errReadClosed { fds.append(pollfd(fd: errPipe[0], events: Int16(POLLIN), revents: 0)) }
      if fds.isEmpty {
        usleep(useconds_t(ms) * 1000)
        return
      }
      _ = fds.withUnsafeMutableBufferPointer { buf in
        Darwin.poll(buf.baseAddress, nfds_t(buf.count), ms)
      }
      drain(outPipe[0], into: &stdout, limit: 4_000_000, closed: &outReadClosed)
      drain(errPipe[0], into: &stderr, limit: 1_000_000, closed: &errReadClosed)
    }

    let until = min(ProcessInfo.processInfo.systemUptime + timeout, deadline)
    var timedOut = false
    var status: Int32 = 0
    var reaped = false
    while !reaped {
      let waited = waitpid(pid, &status, WNOHANG)
      if waited == pid {
        reaped = true
        break
      }
      if waited < 0 && errno != EINTR {
        reaped = true
        break
      }
      if cancellation.isCancelled || ProcessInfo.processInfo.systemUptime >= until {
        timedOut = !cancellation.isCancelled
        _ = kill(-pid, SIGTERM)
        let graceUntil = ProcessInfo.processInfo.systemUptime + 0.3
        while ProcessInfo.processInfo.systemUptime < graceUntil {
          if waitpid(pid, &status, WNOHANG) == pid {
            reaped = true
            break
          }
          pollPipes(ms: 20)
        }
        if !reaped {
          _ = kill(-pid, SIGKILL)
          while waitpid(pid, &status, 0) < 0 && errno == EINTR {}
          reaped = true
        }
        break
      }
      pollPipes(ms: 20)
    }

    // Drain any buffered bytes non-blockingly; never hang if an escaped grandchild kept a pipe open.
    drain(outPipe[0], into: &stdout, limit: 4_000_000, closed: &outReadClosed)
    drain(errPipe[0], into: &stderr, limit: 1_000_000, closed: &errReadClosed)
    if cancellation.isCancelled { throw Stop.cancelled }

    let exitCode: Int32 = (status & 0x7f) == 0 ? ((status >> 8) & 0xff) : (128 + (status & 0x7f))
    return ProcessResult(
      stdout: Self.clip(String(decoding: stdout, as: UTF8.self)),
      stderr: Self.clip(String(decoding: stderr, as: UTF8.self), limit: 8000),
      status: exitCode, timedOut: timedOut)
  }

  /// Keep the head and the tail bounded by UTF-8 byte budget on codepoint boundaries.
  static func clip(_ text: String, limit: Int = outputLimit) -> String {
    let utf8 = text.utf8
    guard utf8.count > limit else { return text }
    let headBudget = limit / 3
    let tailBudget = limit - headBudget
    var headEnd = utf8.index(utf8.startIndex, offsetBy: headBudget)
    while headEnd > utf8.startIndex && (utf8[headEnd] & 0b1100_0000) == 0b1000_0000 {
      utf8.formIndex(before: &headEnd)
    }
    var tailStart = utf8.index(utf8.endIndex, offsetBy: -tailBudget)
    while tailStart < utf8.endIndex && (utf8[tailStart] & 0b1100_0000) == 0b1000_0000 {
      utf8.formIndex(after: &tailStart)
    }
    let keptHead = utf8.distance(from: utf8.startIndex, to: headEnd)
    let keptTail = utf8.distance(from: tailStart, to: utf8.endIndex)
    let omitted = max(0, utf8.count - keptHead - keptTail)
    let head = String(decoding: utf8[..<headEnd], as: UTF8.self)
    let tail = String(decoding: utf8[tailStart...], as: UTF8.self)
    return head + "\n… [\(omitted) bytes omitted] …\n" + tail
  }
}
