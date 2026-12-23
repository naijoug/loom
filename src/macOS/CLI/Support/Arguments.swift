import Darwin
import Foundation
import LoomCore

// Shared CLI plumbing: help text, argument parsing, output helpers and the command context.

let help = """
  Loom · native local agents
    loom acp discover | register ID [--command PROGRAM [--arguments JSON_ARRAY]]
    loom agent models AGENT
    loom agent backend opencode acp|run
    loom project add PATH | project list
    loom project changes [--path FILE]          uncommitted changes against the last commit
    loom project commit --message TEXT (FILE… | --all)   commit exactly these files
    loom project checks [add COMMAND [--name N] | remove N] [--auto on|off] [--rounds N]
    loom project check                          run the checks; --auto runs them after each turn that
                   changes files and asks the agent to fix a failure, up to --rounds times
    Project commands use the project containing the current directory, or --project ID (its folder name or path also works).
    loom worktree list | new NAME [--new-branch B] [--base REF] | new NAME --branch EXISTING
                   a separate checkout on its own branch, so agents can work side by side
    loom worktree merge [NAME]                  merge its branch into the branch it came from
    loom worktree remove NAME [--delete-branch] [--yes] | restore NAME | open PATH
                   --yes also drops uncommitted files and unmerged commits
    loom agent list | agent doctor [codex|claude|opencode] [--test-model]
    --terminal-env uses explicitly exported terminal provider settings for this command.
    In a Loom Agent chat, /compact [focus] summarizes older context now.
    loom agent run [TASK…] [--question T|--stdin] [--project ID] [--continue] [--agent NAME]
                   [--model PROVIDER/MODEL] [--access ask|auto|full]   one task in the current directory
                   (default: Loom Agent, ask in the terminal before edits and commands)
    loom bot list | ask [TEXT…] | set [--name N] [--agent A] [--model M] [--access ask|auto|full]
    loom bot memory|soul|user [--stdin]      print, or replace from stdin, the bot's files
    loom bot task list | add (--every 30m|--daily 09:00|--weekdays 09:00) [--title T] PROMPT…
    loom bot task run|remove|enable|disable ID   --bot ID picks another bot (default: loom)
    loom skill list | new NAME [--description D] | add DIR | remove NAME     (/skill:NAME)
    loom prompt list | new NAME [--description D] | add FILE | remove NAME   (/NAME ARGS)
    loom provider list | presets | remove ID | test ID [--model M] | models ID
    loom provider add ID [--preset NAME] [--api openai|anthropic] [--base-url URL] [--name N]
                         [--model DEFAULT] [--models A,B] [--key-env VAR] [--key-stdin | --clear-key]
                         [--context-window TOKENS]   compaction starts 16k below it (default 128k)
    Providers power the built-in Loom Agent (--agent loom, --model PROVIDER/MODEL).
    loom chat new --project ID [--agent codex|claude|opencode|loom] [--model NAME]
    loom chat send ID --stdin|--question TEXT [--access ask|auto|full | --allow-write] [--request-id ID]
    loom research new [--project ID] --question TEXT [--agent NAME] [--model NAME]
                   [--plan] [--library] [--sources project|web] [--sites DOMAINS]
                   --plan answers with a plan first; --library compares products feature by feature
    loom research ask ID --question TEXT [same options] | research retry ID
    loom library list | show NAME [--feature F | --product P] | check FILE…
                   products, their features and how each one does it (*.library.json)
    loom task list [--all] | add TITLE… [--note TEXT] [--project ID] | show ID | edit ID [TITLE…] [--note TEXT]
    loom task start ID [--agent NAME] [--model NAME] [--access ask|auto|full] [--timeout-seconds N] [--json]
                   send the title and note in a new linked Chat in the task's project or the current project
                   (default: first available local agent, ask before edits and commands)
    loom task done|todo|first|remove ID | link ID CHAT   a linked task follows its chat: doing, then review
    loom plan list | show PATH                  the project's plan documents (docs/plans, TODO.md)
    loom chat|research list | show ID | logs ID
    loom chat|research rename ID TITLE… | pin|unpin|archive|unarchive ID | delete ID --yes
    loom search TEXT…   conversations whose title, questions or answers contain TEXT
    loom chat changes ID [--turn TURN [--path FILE]]   files each writable turn changed
    loom chat revert ID [--turn TURN] [--path FILE] [--redo] --yes   undo a turn's file changes
    loom status   conversations waiting for approval, failed, running or unread
    loom run watch ID [--after-seq N] | run stop ID | runtime info
    loom run steer RUN TEXT…   Loom Agent: add a message to the running turn (after its current tool step)
    loom runtime restart [--close-terminals]   loomd exits when idle; the bundled one takes over
    loom --version
    loom terminal list | new [--agent NAME] [--project ID] [--login] | stop ID
    loom hook status | install claude | uninstall claude
    loom permit list | permit allow ID [--for-chat] | permit deny ID
    --for-chat also allows the same command, or every edit, for the rest of that chat.
    --wait-for-approval allows another client to answer a writable turn.
    loom research sources ID | source ID --turn TURN --index N
    --timeout-seconds N sets the time limit of a turn (1–14400 seconds, default 3600).
    Add --json for structured output. Ctrl-C stops a foreground run.
  """
/// The help of one command group; all of it when the word names none.
func help(for group: String?) -> String {
  guard let group else { return help }
  var kept = [String](), keeping = false
  for line in help.split(separator: "\n", omittingEmptySubsequences: false) {
    if line.hasPrefix("  loom ") {
      let names = line.dropFirst(7).prefix { $0 != " " }.split(separator: "|")
      keeping = names.contains { $0 == group }
    } else if !line.hasPrefix("          ") {
      keeping = false  // A general note, not the continuation of a command.
    }
    if keeping { kept.append(String(line)) }
  }
  return kept.isEmpty ? help : kept.joined(separator: "\n") + "\n  loom --help shows every command."
}

struct Usage: Error {
  let message: String
  init(_ text: String) { message = text }
}
struct Args {
  var options = [String: String](), flags = Set<String>(), words = [String]()
  init(_ input: [String]) throws {
    var i = 0
    while i < input.count {
      let key = input[i]
      i += 1
      if [
        "--json", "--stdin", "--allow-write", "--terminal-env", "--test-model",
        "--wait-for-approval", "--login", "--for-chat", "--close-terminals", "--key-stdin", "--clear-key", "--continue",
        "--yes", "--redo", "--all", "--delete-branch", "--plan", "--library",
      ].contains(key) {
        flags.insert(key)
      } else if [
        "--command", "--arguments", "--project", "--agent", "--model", "--question", "--request-id",
        "--turn", "--index", "--access", "--path",
        "--timeout-seconds", "--after-seq", "--preset", "--name", "--api", "--base-url", "--key-env",
        "--models", "--description", "--context-window", "--bot", "--every", "--daily",
        "--weekdays", "--title", "--message", "--auto", "--rounds",
        "--branch", "--new-branch", "--base", "--feature", "--product", "--sources", "--sites", "--note",
      ].contains(key) {
        guard i < input.count else { throw Usage("Missing value for " + key) }
        options[key] = input[i]
        i += 1
      } else if key.hasPrefix("-") {
        throw Usage("Unknown option " + key)
      } else {
        words.append(key)
      }
    }
  }
  /// `--timeout-seconds`; nil leaves loomd's default.
  func timeLimit() throws -> Int? {
    guard let raw = options["--timeout-seconds"] else { return nil }
    guard let seconds = Int(raw), (1...TurnLimit.maximum).contains(seconds) else {
      throw Usage("Timeout must be 1–\(TurnLimit.maximum) seconds")
    }
    return seconds
  }
  /// The research question with `--plan`, `--library`, `--sources` and `--sites` applied.
  func researchQuestion() throws -> String {
    guard let sources = ResearchBrief.Sources(rawValue: options["--sources"] ?? "any") else {
      throw Usage("Use --sources any, project or web")
    }
    return ResearchBrief(
      planFirst: flags.contains("--plan"), form: flags.contains("--library") ? .library : .report,
      sources: sources, sites: options["--sites"] ?? ""
    ).apply(to: try question())
  }
  func question() throws -> String {
    if flags.contains("--stdin") {
      guard options["--question"] == nil else { throw Usage("Choose one input source") }
      var d = Data()
      while d.count <= 65536 {
        let part =
          try FileHandle.standardInput.read(upToCount: min(8192, 65537 - d.count)) ?? Data()
        if part.isEmpty { break }
        d.append(part)
      }
      guard d.count <= 65536, let text = String(data: d, encoding: .utf8) else {
        throw Usage("Invalid question")
      }
      return text
    }
    guard let text = options["--question"], !text.isEmpty else {
      throw Usage("Pass --question or --stdin")
    }
    return text
  }
}
func writeLine(_ value: String, to handle: FileHandle = .standardOutput) {
  handle.write(Data((value + "\n").utf8))
}
func json<T: Encodable>(_ value: T) throws -> String {
  let encoder = JSONEncoder()
  encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
  return String(decoding: try encoder.encode(value), as: UTF8.self)
}

/// Parsed invocation passed to every command group. Each group returns nil when the words
/// are not one of its commands, so `main` can try the groups in order.
struct CLI {
  let a: Args
  var w: [String] { a.words }
  /// `--json`: one JSON value per line instead of human text.
  let machine: Bool
  let db: DaemonClient
  /// Idempotency key for mutating calls (`--request-id`, or a fresh UUID).
  let mutationID: String
}
