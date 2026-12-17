import Darwin
import Foundation
import LoomCore

// Entry point of loomd, the background service. Parses `--profile` and runs the daemon
// loop from LoomCore (`runDaemon`).

signal(SIGPIPE, SIG_IGN)
superviseIfRequested()
do {
  let args = Array(CommandLine.arguments.dropFirst())
  if args == ["--version"] {
    print("loomd \(LoomVersion.current)")
    exit(0)
  }
  guard args.isEmpty || (args.count == 2 && args[0] == "--profile") else {
    throw LoomError("Usage: loomd [--profile DIRECTORY] | --version")
  }
  try runDaemon(base: args.last.map(URL.init(fileURLWithPath:)))
} catch {
  FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
  exit(1)
}
