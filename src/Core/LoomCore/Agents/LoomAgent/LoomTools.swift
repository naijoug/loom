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

  /// Run a program without a shell of our own; stops on cancellation, the turn deadline or
  /// `timeout`, and keeps the head and tail of large outputs.
  func execute(_ program: URL, _ arguments: [String], timeout: TimeInterval) throws -> ProcessResult
  {
    let process = Process()
    process.executableURL = program
    process.arguments = arguments
    process.currentDirectoryURL = root
    process.environment = environment
    process.standardInput = FileHandle.nullDevice
    let out = Pipe(), err = Pipe()
    process.standardOutput = out
    process.standardError = err
    let lock = NSLock()
    var stdout = Data(), stderr = Data()
    func collect(_ handle: FileHandle, _ into: @escaping (Data) -> Void) {
      handle.readabilityHandler = { h in
        let chunk = h.availableData
        if chunk.isEmpty { h.readabilityHandler = nil } else { lock.withLock { into(chunk) } }
      }
    }
    collect(out.fileHandleForReading) { if stdout.count < 4_000_000 { stdout.append($0) } }
    collect(err.fileHandleForReading) { if stderr.count < 1_000_000 { stderr.append($0) } }
    try process.run()
    let until = min(ProcessInfo.processInfo.systemUptime + timeout, deadline)
    var timedOut = false
    while process.isRunning {
      if cancellation.isCancelled || ProcessInfo.processInfo.systemUptime >= until {
        timedOut = !cancellation.isCancelled
        kill(-process.processIdentifier, SIGTERM)
        process.terminate()
        Thread.sleep(forTimeInterval: 0.3)
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        break
      }
      Thread.sleep(forTimeInterval: 0.02)
    }
    process.waitUntilExit()
    // Drain what is left after the process closed its ends.
    Thread.sleep(forTimeInterval: 0.02)
    out.fileHandleForReading.readabilityHandler = nil
    err.fileHandleForReading.readabilityHandler = nil
    let restOut = (try? out.fileHandleForReading.readToEnd()) ?? nil
    let restErr = (try? err.fileHandleForReading.readToEnd()) ?? nil
    if cancellation.isCancelled { throw Stop.cancelled }
    return lock.withLock {
      if let restOut { stdout.append(restOut) }
      if let restErr { stderr.append(restErr) }
      return ProcessResult(
        stdout: Self.clip(String(decoding: stdout, as: UTF8.self)),
        stderr: Self.clip(String(decoding: stderr, as: UTF8.self), limit: 8000),
        status: process.terminationStatus, timedOut: timedOut)
    }
  }

  /// Keep the head and the tail; the middle of long outputs is rarely what the model needs.
  static func clip(_ text: String, limit: Int = outputLimit) -> String {
    guard text.utf8.count > limit else { return text }
    let head = String(text.prefix(limit / 3))
    let tail = String(text.suffix(limit * 2 / 3))
    return head + "\n… [\(text.utf8.count - limit) bytes omitted] …\n" + tail
  }
}
