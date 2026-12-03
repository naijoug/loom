import Foundation
import XCTest

@testable import LoomCore

final class PipeInboxTests: XCTestCase {
  func testBackpressureOnStdoutDoesNotBlockStderr() throws {
    let output = Pipe()
    let errors = Pipe()
    let inbox = PipeInbox(
      output: output.fileHandleForReading.fileDescriptor,
      errors: errors.fileHandleForReading.fileDescriptor)
    defer { inbox.close() }
    let bytes = Data(repeating: 65, count: 2 * 1024 * 1024)
    let drained = expectation(description: "stderr writer finished during stdout backpressure")
    DispatchQueue.global().async {
      output.fileHandleForWriting.write(bytes)
      try? output.fileHandleForWriting.close()
    }
    DispatchQueue.global().async {
      errors.fileHandleForWriting.write(bytes)
      try? errors.fileHandleForWriting.close()
      drained.fulfill()
    }
    wait(for: [drained], timeout: 5)
    var received = Data()
    let end = Date().addingTimeInterval(5)
    while Date() < end {
      do { received.append(try inbox.take(command: true)) } catch Stop.disconnected { break }
    }
    XCTAssertEqual(received.count, bytes.count)
    XCTAssertTrue(received == bytes)
  }
}
