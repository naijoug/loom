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
    loom agent list | agent doctor [codex|claude|opencode] [--test-model]
    --terminal-env uses explicitly exported terminal provider settings for this command.
    In a Loom Agent chat, /compact [focus] summarizes older context now.
    loom agent run [TASK…] [--question T|--stdin] [--project ID] [--continue] [--agent NAME]
                   [--model PROVIDER/MODEL] [--access ask|full]   one task in the current directory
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
    loom research ask ID --question TEXT | research retry ID
    loom chat|research list | show ID | logs ID
    loom chat changes ID [--turn TURN [--path FILE]]   files each writable turn changed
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
    --timeout-seconds N sets the time limit (1–1200 seconds).
    Add --json for structured output. Ctrl-C stops a foreground run.
  """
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
      ].contains(key) {
        flags.insert(key)
      } else if [
        "--command", "--arguments", "--project", "--agent", "--model", "--question", "--request-id",
        "--turn", "--index", "--access", "--path",
        "--timeout-seconds", "--after-seq", "--preset", "--name", "--api", "--base-url", "--key-env",
        "--models", "--description", "--context-window", "--bot", "--every", "--daily",
        "--weekdays", "--title",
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
