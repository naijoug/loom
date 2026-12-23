import Foundation
import LoomCore

// `loom library …`: product libraries from research, one product or one feature at a time.

extension CLI {
  func libraryCommand() throws -> Int32? {
    guard w.first == "library", w.count >= 2 else { return nil }
    switch (w[1], w.count) {
    case ("list", 2):
      let all = try db.libraries()
      if machine { writeLine(try json(all)); return 0 }
      if all.isEmpty { writeLine("No library yet. Add docs/research/NAME.library.json, or: loom research new --library --question TEXT") }
      for item in all {
        writeLine(
          item.problem.map { "\(item.title)  \($0)" }
            ?? "\(item.title)  \(item.products) products, \(item.features) features  \(item.path ?? "from research \(item.conversation ?? "")")")
      }
      return 0
    case ("check", 3...):
      var code: Int32 = 0
      for path in w.dropFirst(2) {
        do {
          let library = try ResearchLibrary.parse(Data(contentsOf: URL(fileURLWithPath: path)))
          writeLine("\(path): \(library.others.count) products, \(library.features.count) features")
        } catch {
          writeLine("\(path): \(error.localizedDescription)", to: .standardError)
          code = 1
        }
      }
      return code
    case ("show", 3):
      let library = try db.library(find(w[2]).id)
      if let feature = a.options["--feature"] { return try show(feature: feature, in: library) }
      if let product = a.options["--product"] { return try show(product: product, in: library) }
      if machine { writeLine(try json(library)); return 0 }
      writeLine(library.title)
      for section in library.sections {
        writeLine("\n" + section.group.title)
        for feature in section.features {
          let own = library.own.map { "  \($0.name): \($0.status(feature.id).rawValue)" } ?? ""
          writeLine("  \(feature.id)  \(feature.title)  \(library.having(feature.id).count)/\(library.others.count)\(own)")
        }
      }
      writeLine("\nProducts: " + library.others.map(\.name).joined(separator: ", "))
      return 0
    default: return nil
    }
  }

  private func find(_ key: String) throws -> LibraryInfo {
    let all = try db.libraries()
    if let exact = all.first(where: { $0.id == key || $0.title == key }) { return exact }
    let near = all.filter { $0.title.localizedCaseInsensitiveContains(key) || $0.path?.contains(key) == true }
    guard near.count == 1 else {
      throw LoomError(near.isEmpty ? "No library matches " + key : "Several libraries match: " + near.map(\.title).joined(separator: ", "))
    }
    return near[0]
  }

  private func show(feature key: String, in library: ResearchLibrary) throws -> Int32 {
    guard let feature = library.features.first(where: { $0.id == key || $0.title.localizedCaseInsensitiveContains(key) })
    else { throw LoomError("No feature matches " + key) }
    let products = (library.own.map { [$0] } ?? []) + library.having(feature.id)
    if machine {
      writeLine(try json(Dictionary(uniqueKeysWithValues: products.compactMap { p in p.features[feature.id].map { (p.name, $0) } })))
      return 0
    }
    writeLine("\(feature.id)  \(feature.title)")
    for product in products { describe(product.name, product.features[feature.id]) }
    return 0
  }

  private func show(product key: String, in library: ResearchLibrary) throws -> Int32 {
    guard let product = library.products.first(where: { $0.id == key || $0.name.localizedCaseInsensitiveContains(key) })
    else { throw LoomError("No product matches " + key) }
    if machine { writeLine(try json(product)); return 0 }
    writeLine([product.name, product.url].compactMap { $0 }.joined(separator: "  "))
    if let summary = product.summary { writeLine(summary) }
    for feature in library.features where product.status(feature.id).present {
      describe("\(feature.id) \(feature.title)", product.features[feature.id])
    }
    return 0
  }

  private func describe(_ name: String, _ finding: ResearchLibrary.Finding?) {
    writeLine("\n\(name)  [\(finding?.status.rawValue ?? "unknown")]")
    if let how = finding?.how { writeLine(how.split(separator: "\n").map { "  " + $0 }.joined(separator: "\n")) }
    for source in finding?.sources ?? [] { writeLine("  " + source) }
  }
}
