import AppKit
import LoomCore
import UniformTypeIdentifiers

/// From the library back to work: start a comparison, refresh a topic, or study one feature. Each
/// opens a new Research with the question written, so the user can change it before sending.
extension Workspace {
  static let comparison = "对比：\n我最关心：\n如果只写了一类产品，由你挑选 5–8 个有代表性的。"

  func compareProducts() {
    compose(
      Self.comparison,
      ResearchBrief(planFirst: true, form: .library))
  }

  func updateLibrary(_ info: LibraryInfo, _ library: ResearchLibrary) {
    let place = info.path.map { "（现有资料在 \($0)）" } ?? ""
    compose(
      "更新「\(library.title)」资料库\(place)：核对现有产品的变化，补上新出现的产品和还没写明的做法。保留原有的功能编号，输出完整的资料库。",
      ResearchBrief(planFirst: true, form: .library), project: info.project)
  }

  func studyFeature(_ feature: ResearchLibrary.Feature, in library: ResearchLibrary, _ info: LibraryInfo) {
    let names = library.having(feature.id).prefix(4).map(\.name).joined(separator: "、")
    let own = library.own?.name ?? "我的项目"
    compose(
      "「\(feature.title)」这个功能，\(names.isEmpty ? "同类产品" : names) 分别怎样实现？比较交互、数据和边界情况，再说明 \(own) 应该怎样做、改哪些代码。",
      ResearchBrief(), project: info.project)
  }

  /// The library in a Research answer.
  func openLibrary(turn: String) {
    page = .library
    library.show(id: "turn:" + turn, conversation: selected, db)
  }

  func exportLibrary(_ library: ResearchLibrary) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    guard let data = try? encoder.encode(library) else { return }
    export(data, name: library.title + ResearchLibrary.fileSuffix, type: .json)
  }

  func export(_ data: Data, name: String, type: UTType) {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-")
    panel.allowedContentTypes = [type]
    if let path = projectPath {
      let docs = URL(fileURLWithPath: path).appendingPathComponent("docs")
      panel.directoryURL = FileManager.default.fileExists(atPath: docs.path) ? docs : URL(fileURLWithPath: path)
    }
    panel.begin { [weak self] response in
      guard response == .OK, let url = panel.url else { return }
      do { try data.write(to: url, options: .atomic) } catch { self?.error = error.localizedDescription }
    }
  }
}
