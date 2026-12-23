import XCTest

@testable import LoomCore

/// A kept Agent process is started by one turn's thread and closed by another's.
final class ChildExitTests: XCTestCase {
  func testProcessesClosedOnAnotherThreadNeverHang() throws {
    let workers = DispatchQueue.global(qos: .userInitiated)
    let all = DispatchGroup()
    let slots = DispatchSemaphore(value: 8)
    for _ in 0..<600 {
      guard slots.wait(timeout: .now() + 20) == .success else {
        return XCTFail("Closing a process did not return")
      }
      workers.async(group: all) {
        let process = Process(), input = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/cat")
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        let exit = ChildExit(of: process)
        do { try process.run() } catch {
          slots.signal()
          return XCTFail("\(error)")
        }
        all.enter()
        workers.asyncAfter(deadline: .now() + .microseconds(Int.random(in: 0...3000))) {
          try? input.fileHandleForWriting.close()
          if process.isRunning { process.terminate() }
          exit.wait()
          slots.signal()
          all.leave()
        }
      }
    }
    XCTAssertEqual(all.wait(timeout: .now() + 20), .success)
  }
}
