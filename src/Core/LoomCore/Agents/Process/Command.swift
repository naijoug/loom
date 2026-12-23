import Darwin
import Foundation

/// Runs one program without a shell of Loom's own, in its own process group, so stopping it also
/// stops what it started. Used by the Loom Agent's tools, project checks and commits.
struct Command {
  let program: URL
  let arguments: [String]
  let directory: URL
  let environment: [String: String]
  /// Send stderr to the same stream as stdout, in the order the program wrote them.
  var merged = false
  var input = Data()

  struct Result {
    var stdout = "", stderr = ""
    var status: Int32 = 0
    var timedOut = false, cancelled = false
  }

  /// Drains non-blockingly and never hangs on a pipe that an escaped grandchild kept open.
  /// `onOutput` receives stdout chunks as they arrive. With `reapGroup`, children the program
  /// left running in its group are killed once it exits.
  func run(
    timeout: TimeInterval, cancellation: Cancellation, reapGroup: Bool = false,
    onOutput: ((Data) -> Void)? = nil
  ) throws -> Result {
    var outPipe: [Int32] = [-1, -1]
    var errPipe: [Int32] = [-1, -1]
    var stdin: Int32 = -1
    func closeAll(_ fds: [Int32]) { for fd in fds where fd >= 0 { close(fd) } }
    guard pipe(&outPipe) == 0 else { throw LoomError("Failed to create stdout pipe (errno \(errno))") }
    guard pipe(&errPipe) == 0 else {
      closeAll(outPipe)
      throw LoomError("Failed to create stderr pipe (errno \(errno))")
    }
    if !input.isEmpty {
      do { stdin = try Self.inputFile(input) } catch {
        closeAll(outPipe + errPipe)
        throw error
      }
    }
    var outReadClosed = false, errReadClosed = false
    defer {
      if !outReadClosed { close(outPipe[0]) }
      if !errReadClosed { close(errPipe[0]) }
    }

    var actions: posix_spawn_file_actions_t?
    posix_spawn_file_actions_init(&actions)
    defer { posix_spawn_file_actions_destroy(&actions) }
    posix_spawn_file_actions_addchdir_np(&actions, directory.path)
    if stdin >= 0 {
      posix_spawn_file_actions_adddup2(&actions, stdin, STDIN_FILENO)
    } else {
      posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
    }
    posix_spawn_file_actions_adddup2(&actions, outPipe[1], STDOUT_FILENO)
    posix_spawn_file_actions_adddup2(&actions, merged ? outPipe[1] : errPipe[1], STDERR_FILENO)

    var attr: posix_spawnattr_t?
    posix_spawnattr_init(&attr)
    defer { posix_spawnattr_destroy(&attr) }
    // Only the three standard streams reach the program; loomd's other descriptors stay private.
    posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT))
    posix_spawnattr_setpgroup(&attr, 0)

    var argv: [UnsafeMutablePointer<CChar>?] = ([program.path] + arguments).map { strdup($0) } + [nil]
    var envp: [UnsafeMutablePointer<CChar>?] = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
    defer {
      for ptr in argv { free(ptr) }
      for ptr in envp { free(ptr) }
    }

    var pid: pid_t = 0
    let spawnErr = posix_spawn(&pid, program.path, &actions, &attr, &argv, &envp)
    closeAll([outPipe[1], errPipe[1], stdin])
    guard spawnErr == 0 else {
      throw LoomError("Failed to launch \(program.path): \(String(cString: strerror(spawnErr)))")
    }

    _ = fcntl(outPipe[0], F_SETFL, fcntl(outPipe[0], F_GETFL) | O_NONBLOCK)
    _ = fcntl(errPipe[0], F_SETFL, fcntl(errPipe[0], F_GETFL) | O_NONBLOCK)

    var stdout = Data(), stderr = Data()
    var scratch = [UInt8](repeating: 0, count: 16_384)
    func drain(_ fd: Int32, closed: inout Bool, receive: (Data) -> Void) {
      guard !closed else { return }
      for _ in 0..<64 {
        let n = Darwin.read(fd, &scratch, scratch.count)
        if n > 0 {
          receive(Data(scratch.prefix(n)))
        } else if n < 0 && errno == EINTR {
          continue
        } else if n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK) {
          return
        } else {
          close(fd)
          closed = true
          return
        }
      }
    }
    func drainAll() {
      drain(outPipe[0], closed: &outReadClosed) { chunk in
        if let onOutput { onOutput(chunk) }
        else if stdout.count < 4_000_000 { stdout.append(chunk.prefix(4_000_000 - stdout.count)) }
      }
      drain(errPipe[0], closed: &errReadClosed) { chunk in
        if stderr.count < 1_000_000 { stderr.append(chunk.prefix(1_000_000 - stderr.count)) }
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
      _ = Darwin.poll(&fds, nfds_t(fds.count), ms)
      drainAll()
    }

    let until = ProcessInfo.processInfo.systemUptime + timeout
    var result = Result()
    var status: Int32 = 0
    var reaped = false
    while !reaped {
      let waited = waitpid(pid, &status, WNOHANG)
      if waited == pid || (waited < 0 && errno != EINTR) { break }
      if cancellation.isCancelled || ProcessInfo.processInfo.systemUptime >= until {
        result.cancelled = cancellation.isCancelled
        result.timedOut = !result.cancelled
        _ = kill(-pid, SIGTERM)
        let graceUntil = ProcessInfo.processInfo.systemUptime + 0.3
        while !reaped, ProcessInfo.processInfo.systemUptime < graceUntil {
          reaped = waitpid(pid, &status, WNOHANG) == pid
          if !reaped { pollPipes(ms: 20) }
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
    if reapGroup { _ = kill(-pid, SIGKILL) }
    drainAll()

    result.status = (status & 0x7f) == 0 ? ((status >> 8) & 0xff) : (128 + (status & 0x7f))
    result.stdout = String(decoding: stdout, as: UTF8.self)
    result.stderr = String(decoding: stderr, as: UTF8.self)
    return result
  }

  /// An unlinked temporary file: unlike a pipe it cannot block on a program that never reads.
  private static func inputFile(_ data: Data) throws -> Int32 {
    var template = Array(
      FileManager.default.temporaryDirectory.appendingPathComponent("loom-input.XXXXXX").path.utf8CString)
    let fd = mkstemp(&template)
    guard fd >= 0 else { throw LoomError("Failed to create an input file (errno \(errno))") }
    unlink(template)
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
    do {
      try handle.write(contentsOf: data)
      try handle.seek(toOffset: 0)
    } catch {
      close(fd)
      throw error
    }
    return fd
  }
}
