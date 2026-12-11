import Darwin
import Foundation

/// Dispatch drains both pipes concurrently with the turn worker (including while idle).
/// Apply backpressure to stdout only; drain and categorize stderr independently.
final class PipeInbox {
  private let io = DispatchQueue(label: "loom.agent.pipes", qos: .utility)
  private let ready = NSCondition()
  private let stdout, stderr: DispatchSourceRead
  private var buffer = Data()
  private var ended = false
  private var diagnostic = ""
  private var paused = false  // io queue only
  private var stopped = false  // io queue only
  private var stderrEnded = false  // io queue only
  private let highWater = 256 * 1024

  init(output: Int32, errors: Int32) {
    stdout = DispatchSource.makeReadSource(fileDescriptor: output, queue: io)
    stderr = DispatchSource.makeReadSource(fileDescriptor: errors, queue: io)
    stdout.setEventHandler { [weak self] in self?.read(output, isError: false) }
    stderr.setEventHandler { [weak self] in self?.read(errors, isError: true) }
    stdout.resume()
    stderr.resume()
  }
  private func read(_ fd: Int32, isError: Bool) {
    guard !stopped else { return }
    var bytes = [UInt8](repeating: 0, count: 32768)
    let n = Darwin.read(fd, &bytes, bytes.count)
    guard n >= 0 || (errno != EINTR && errno != EAGAIN) else { return }
    ready.lock()
    defer { ready.unlock() }
    if n <= 0 {
      if isError {
        stderrEnded = true
        stderr.cancel()
      } else {
        ended = true
        stdout.cancel()
      }
    } else if isError {
      // A later generic chunk must not hide a precise cause found earlier.
      let found = safeDiagnostic(String(decoding: bytes.prefix(n), as: UTF8.self))
      if found != Diagnostic.generic || diagnostic.isEmpty { diagnostic = found }
    } else {
      buffer.append(contentsOf: bytes.prefix(n))
      if buffer.count >= highWater && !paused {
        stdout.suspend()
        paused = true
      }
    }
    ready.broadcast()
  }
  var lastDiagnostic: String { ready.withLock { diagnostic } }
  var connected: Bool { ready.withLock { !ended } }
  func take(command: Bool) throws -> Data {
    ready.lock()
    if buffer.isEmpty && !(ended && (!command || stderrEnded)) {
      _ = ready.wait(until: Date().addingTimeInterval(0.075))
    }
    let chunk = buffer
    buffer = Data()
    let eof = ended && (!command || stderrEnded)
    ready.unlock()
    if !chunk.isEmpty {
      io.async { [weak self] in
        guard let self, self.paused, !self.stopped else { return }
        self.stdout.resume()
        self.paused = false
      }
    } else if eof {
      throw Stop.disconnected
    }
    return chunk
  }
  func close() {
    io.sync {
      stopped = true
      if paused {
        stdout.resume()
        paused = false
      }
      stdout.cancel()
      stderr.cancel()
    }
  }
}
