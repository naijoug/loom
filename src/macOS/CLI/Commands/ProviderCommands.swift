import Foundation
import LoomCore

// Model providers for the Loom Agent: `provider list|presets|add|remove|test|models`.

extension CLI {
  func providerCommand() async throws -> Int32? {
    guard w.first == "provider", w.count >= 2 else { return nil }
    switch (w[1], w.count) {
    case ("list", 2):
      let all = try db.providers()
      if machine {
        writeLine(try json(all))
      } else if all.isEmpty {
        writeLine("No providers. Add one with: loom provider add ID --preset deepseek")
      }
      for p in all where !machine {
        let key = p.hasKey ? "key saved" : p.keyEnv.map { "$" + $0 } ?? (p.isLocal ? "local" : "no key")
        writeLine(
          [p.id, p.name, p.api.rawValue, p.baseURL, p.defaultModel ?? "-", key].joined(separator: "  "))
      }
      return 0
    case ("presets", 2):
      for p in ModelProvider.presets {
        writeLine(
          machine
            ? try json(["id": p.id, "name": p.name, "api": p.api.rawValue, "baseURL": p.baseURL])
            : [p.id, p.name, p.api.rawValue, p.baseURL].joined(separator: "  "))
      }
      return 0
    case ("add", 3):
      let preset = try a.options["--preset"].map { id in
        guard let p = ModelProvider.presets.first(where: { $0.id == id }) else {
          throw Usage("Unknown preset " + id + ". See: loom provider presets")
        }
        return p
      }
      let existing = try db.providers().first { $0.id == w[2] }
      guard let apiName = a.options["--api"] ?? preset?.api.rawValue ?? existing?.api.rawValue,
        let api = ModelProvider.API(rawValue: apiName)
      else { throw Usage("--api openai|anthropic is required without a preset") }
      guard let base = a.options["--base-url"] ?? preset?.baseURL ?? existing?.baseURL else {
        throw Usage("--base-url is required without a preset")
      }
      let models = a.options["--models"].map {
        $0.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
      }
      let window = try a.options["--context-window"].map { raw -> Int in
        guard let n = Int(raw) else { throw Usage("--context-window expects a token count") }
        return n
      }
      let provider = ModelProvider(
        id: w[2], name: a.options["--name"] ?? preset?.name ?? existing?.name ?? w[2], api: api,
        baseURL: base, keyEnv: a.options["--key-env"] ?? preset?.keyEnv ?? existing?.keyEnv,
        models: models ?? existing?.models ?? [],
        defaultModel: a.options["--model"] ?? existing?.defaultModel ?? preset?.defaultModel,
        contextWindow: window ?? existing?.contextWindow)
      var key: String?
      if a.flags.contains("--key-stdin") {
        // Read from stdin so the key stays out of shell history and the process list.
        let data = try FileHandle.standardInput.read(upToCount: 8192) ?? Data()
        key = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
      } else if a.flags.contains("--clear-key") {
        key = ""
      }
      try db.saveProvider(provider, key: key)
      writeLine(machine ? try json(["id": provider.id]) : "Saved " + provider.id)
      return 0
    case ("remove", 3):
      try db.deleteProvider(w[2])
      writeLine(machine ? try json(["id": w[2]]) : "Removed " + w[2])
      return 0
    case ("test", 3):
      db.useEnvironment(await ShellEnvironment.shared.snapshot())
      let model = try db.testProvider(w[2], model: a.options["--model"])
      writeLine(machine ? try json(["model": model]) : "OK · " + model)
      return 0
    case ("models", 3):
      db.useEnvironment(await ShellEnvironment.shared.snapshot())
      let models = try db.remoteModels(w[2])
      writeLine(machine ? try json(models) : models.joined(separator: "\n"))
      return 0
    default:
      throw Usage(help)
    }
  }
}
