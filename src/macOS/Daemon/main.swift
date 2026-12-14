import Foundation
import LoomCore

// Entry point of loomd, the background service. Parses `--profile` and runs the daemon
// loop from LoomCore (`runDaemon`).

superviseIfRequested()
do {
  let args = Array(CommandLine.arguments.dropFirst())
  guard args.isEmpty || (args.count == 2 && args[0] == "--profile") else {
    throw LoomError("Usage: loomd [--profile DIRECTORY]")
  }
  try runDaemon(base: args.last.map(URL.init(fileURLWithPath:)))
} catch {
  FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
  exit(1)
}
