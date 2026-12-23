import Darwin
import Foundation
import LoomCore

// Entry point of the `loom` CLI. It parses arguments, connects to loomd through DaemonClient
// and hands the words to each command group in Commands/ in turn. Shared parsing and output
// helpers live in Support/Arguments.swift.

func main() async throws -> Int32 {
  let raw = Array(CommandLine.arguments.dropFirst())
  if raw == ["--version"] || raw == ["version"] {
    writeLine("loom \(LoomVersion.current)")
    return 0
  }
  if raw.isEmpty || raw.contains("--help") || raw == ["-h"] {
    writeLine(help(for: raw.first))
    return 0
  }
  let a = try Args(raw)
  let w = a.words
  let machine = a.flags.contains("--json")
  guard w.count >= 2 || w == ["status"] else { throw Usage(help) }
  let db = try DaemonClient()
  let mutationID = a.options["--request-id"] ?? UUID().uuidString
  let cli = CLI(a: a, machine: machine, db: db, mutationID: mutationID)
  if let code = try await cli.terminalCommand() { return code }
  if let code = try await cli.agentSetupCommand() { return code }
  if let code = try await cli.providerCommand() { return code }
  if let code = try cli.resourceCommand() { return code }
  if let code = try await cli.botCommand() { return code }
  if let code = try await cli.runtimeCommand() { return code }
  // Commands that start agents need the login-shell environment first.
  if w.starts(with: ["task", "start"])
    || (["agent", "chat", "research"].contains(w[0])
      && ["list", "new", "doctor", "send", "ask", "retry", "run"].contains(w[1]))
  {
    db.useEnvironment(
      await ShellEnvironment.shared.snapshot(terminal: a.flags.contains("--terminal-env")))
  }
  if let code = try await cli.agentRunCommand() { return code }
  if let code = try await cli.agentCommand() { return code }
  if let code = try cli.projectCommand() { return code }
  if let code = try cli.worktreeCommand() { return code }
  if let code = try cli.libraryCommand() { return code }
  if let code = try cli.taskCommand() { return code }
  if let code = try cli.conversationListCommand() { return code }
  return try await cli.conversationCommand()
}
superviseIfRequested()
do { exit(try await main()) } catch let error as Usage {
  // A command that matched nothing names itself and shows its own group, not the whole page.
  let words = CommandLine.arguments.dropFirst().prefix { !$0.hasPrefix("-") }
  writeLine(
    error.message == help
      ? "Unknown or incomplete command: loom \(words.prefix(2).joined(separator: " "))\n" + help(for: words.first)
      : error.message, to: .standardError)
  exit(2)
} catch {
  writeLine(error.localizedDescription, to: .standardError)
  exit(1)
}
