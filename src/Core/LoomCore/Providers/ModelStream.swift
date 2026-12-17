import Foundation

/// A streaming HTTP response read line by line on the agent's worker thread.
/// URLSession delivers bytes on its own queue; `nextLine(wait:)` blocks briefly so the caller
/// can keep checking cancellation, deadlines and approvals between lines.
final class ModelStream: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  enum Line {
    case line(String)
    case idle
    case end
  }

  /// Tests replace this to route requests through a URLProtocol stub.
  nonisolated(unsafe) static var configuration: URLSessionConfiguration = {
    let c = URLSessionConfiguration.ephemeral
    c.timeoutIntervalForRequest = 300
    c.timeoutIntervalForResource = 1800
    c.urlCache = nil
    c.httpCookieStorage = nil
    return c
  }()

  private let condition = NSCondition()
  private var buffer = Data()
  private var finished = false
  private var failure: Error?
  private var statusCode: Int?
  private var received = 0
  private var session: URLSession?
  private var task: URLSessionDataTask?
  private let initialOrigin: (scheme: String, host: String, port: Int?)?
  static let byteLimit = 32 * 1024 * 1024

  init(_ request: URLRequest) {
    if let url = request.url, let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased() {
      self.initialOrigin = (scheme, host, url.port)
    } else {
      self.initialOrigin = nil
    }
    super.init()
    let session = URLSession(
      configuration: Self.configuration, delegate: self, delegateQueue: nil)
    self.session = session
    let task = session.dataTask(with: request)
    self.task = task
    task.resume()
  }

  var status: Int? { condition.withLock { statusCode } }

  /// Wait up to `wait` for the response head. Returns true once a status arrived or the
  /// request finished (a transport failure then surfaces from `nextLine`).
  func awaitHead(wait: TimeInterval = 0.1) -> Bool {
    condition.withLock {
      if statusCode == nil && !finished {
        _ = condition.wait(until: Date().addingTimeInterval(wait))
      }
      return statusCode != nil || finished
    }
  }

  func cancel() {
    task?.cancel()
    session?.invalidateAndCancel()
    session = nil
  }

  deinit { session?.invalidateAndCancel() }

  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    if let origin = initialOrigin, let nextURL = request.url,
       nextURL.scheme?.lowercased() == origin.scheme,
       nextURL.host?.lowercased() == origin.host,
       nextURL.port == origin.port
    {
      completionHandler(request)
      return
    }
    condition.withLock {
      failure = LoomError("模型端点发生跨源重定向，已拒绝转发凭据。")
      finished = true
      condition.broadcast()
    }
    completionHandler(nil)
  }

  func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
  ) {
    condition.withLock {
      statusCode = (response as? HTTPURLResponse)?.statusCode
      condition.broadcast()
    }
    completionHandler(.allow)
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    condition.withLock {
      received += data.count
      if received > Self.byteLimit {
        failure = LoomError("模型响应超过 32 MiB，已停止读取。")
        finished = true
        dataTask.cancel()
      } else {
        buffer.append(data)
      }
      condition.broadcast()
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    condition.withLock {
      if failure == nil, let error, (error as NSError).code != NSURLErrorCancelled {
        failure = error
      }
      finished = true
      condition.broadcast()
    }
    session.finishTasksAndInvalidate()
  }

  /// The next full line without its terminator, `.idle` when nothing arrived within `wait`,
  /// or `.end` once the response is complete and drained. Throws transport failures.
  func nextLine(wait: TimeInterval = 0.1) throws -> Line {
    condition.lock()
    defer { condition.unlock() }
    let until = Date().addingTimeInterval(wait)
    while true {
      if let newline = buffer.firstIndex(of: 0x0A) {
        var line = buffer[buffer.startIndex..<newline]
        buffer.removeSubrange(buffer.startIndex...newline)
        if line.last == 0x0D { line = line.dropLast() }
        return .line(String(decoding: line, as: UTF8.self))
      }
      if finished {
        if let failure { throw failure }
        if !buffer.isEmpty {
          let rest = String(decoding: buffer, as: UTF8.self)
          buffer.removeAll()
          return .line(rest)
        }
        return .end
      }
      if !condition.wait(until: until) { return .idle }
    }
  }

  /// Whole body, for error responses and small JSON requests.
  func body(limit: Int = 1 << 20, poll: () throws -> Void) throws -> Data {
    while true {
      try poll()
      let done: Bool = condition.withLock {
        if !finished { _ = condition.wait(until: Date().addingTimeInterval(0.1)) }
        return finished
      }
      if done { break }
    }
    return try condition.withLock {
      if let failure { throw failure }
      return Data(buffer.prefix(limit))
    }
  }
}

/// Neutral conversation records shared by both wire protocols and saved in Loom Agent sessions.
struct LoomMessage: Codable, Equatable {
  enum Role: String, Codable { case user, assistant, tool }
  var role: Role
  var text: String
  /// Assistant tool calls.
  var calls: [LoomToolCall]? = nil
  /// DeepSeek-style reasoning that must accompany tool calls in the same turn.
  var reasoning: String? = nil
  /// Tool result fields.
  var callID: String? = nil
  var toolName: String? = nil
  var isError: Bool? = nil
}

struct LoomToolCall: Codable, Equatable {
  var id: String
  var name: String
  /// JSON object text as the model produced it.
  var arguments: String
}

struct ToolSpec {
  let name: String
  let description: String
  let parameters: JSON
}

/// What one streamed model request produced.
struct ModelReply {
  var text = ""
  var reasoning = ""
  var calls = [LoomToolCall]()
  var stopReason: String?
  var model: String?
  var usage = TurnUsage()
}
