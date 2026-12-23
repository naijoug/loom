import XCTest

@testable import LoomCore

/// Product libraries: format checks, reading them from projects and answers, and the brief that
/// travels with a research question.
final class ResearchLibraryTests: XCTestCase {
  private var base: URL!
  private var db: Store!
  private var id = ""
  private var project: URL { base.appendingPathComponent("project") }

  override func setUpWithError() throws {
    base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    base = base.resolvingSymlinksInPath()
    db = try Store(root: base.appendingPathComponent("data"), databaseName: "runtime.sqlite")
    id = try db.register(project.path).id
  }
  override func tearDown() { try? FileManager.default.removeItem(at: base) }

  private let sample = """
    {"format":"loom-library/1","title":"编辑器","groups":[{"id":"g","title":"编辑"}],
     "features":[{"id":"F1","title":"多光标","group":"g"},{"id":"F2","title":"协作"}],
     "products":[
      {"id":"a","name":"A","tags":["桌面","开源"],"note":"notes/a.md","features":{"F1":{"status":"partial","how":"插件"}}},
      {"id":"b","name":"B","tags":["桌面"],"features":{"F1":{"status":"yes"},"F2":{"status":"no"}}},
      {"id":"me","name":"Me","self":true,"tags":["我的"],"features":{}}]}
    """
  private func write(_ text: String, _ path: String) throws {
    let url = project.appendingPathComponent(path)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(to: url, atomically: true, encoding: .utf8)
  }
  private func parse(_ text: String) throws -> ResearchLibrary { try .parse(Data(text.utf8)) }

  func testReadsProductsFeaturesAndTags() throws {
    let library = try parse(sample)
    XCTAssertEqual(library.own?.name, "Me")
    XCTAssertEqual(library.others.map(\.name), ["A", "B"])
    XCTAssertEqual(library.tags, ["桌面", "开源"])
    XCTAssertEqual(library.having("F1").map(\.name), ["B", "A"])
    XCTAssertEqual(library.having("F2"), [])
    XCTAssertEqual(library.products[1].status("missing"), .unknown)
    XCTAssertEqual(library.sections.map(\.group.title), ["编辑", "其他"])
    XCTAssertEqual(try ResearchLibrary.parse(JSONEncoder().encode(library)), library)
  }

  func testNamesWhatIsWrong() {
    func message(_ from: String, _ to: String) -> String {
      do { _ = try parse(sample.replacingOccurrences(of: from, with: to)); return "" } catch {
        return error.localizedDescription
      }
    }
    XCTAssertTrue(message("loom-library/1", "other/1").contains("format"))
    XCTAssertTrue(message("\"F2\":{", "\"F9\":{").contains("F9"))
    XCTAssertTrue(message("\"id\":\"F2\"", "\"id\":\"F1\"").contains("重复"))
    XCTAssertTrue(message("\"status\":\"no\"", "\"status\":\"maybe\"").contains("status"))
    XCTAssertTrue(message("{\"format\"", "\"format\"").contains("JSON"))
  }

  func testFindsLibrariesInProjectsAndReadsTheirNotes() throws {
    try write(sample, "docs/research/editors.library.json")
    try write("{", "docs/broken.library.json")
    try write(sample, "node_modules/x/other.library.json")
    try write("# A", "docs/research/notes/a.md")
    try "secret".write(to: base.appendingPathComponent("outside.md"), atomically: true, encoding: .utf8)
    let found = try db.libraries()
    XCTAssertEqual(found.map(\.path), ["docs/broken.library.json", "docs/research/editors.library.json"])
    XCTAssertNotNil(found[0].problem)
    XCTAssertEqual(found[1].products, 2)
    XCTAssertEqual(try db.library(found[1].id).title, "编辑器")
    XCTAssertEqual(try db.libraryNote(found[1].id, path: "notes/a.md"), "# A")
    XCTAssertThrowsError(try db.libraryNote(found[1].id, path: "../../../outside.md"))
    XCTAssertThrowsError(try db.libraryNote(found[1].id, path: "editors.library.json"))
    XCTAssertThrowsError(try db.library("file:\(id):docs/research/notes/a.md"))
  }

  func testReadsTheLibraryOutOfAnAnswer() throws {
    let answer = "# 结论\n\n选 B。\n\n```loom-library\n\(sample)\n```\n\n待查：价格"
    let found = try XCTUnwrap(ResearchLibrary.extract(answer))
    XCTAssertEqual(found.library.title, "编辑器")
    XCTAssertTrue(found.text.hasPrefix("# 结论") && found.text.hasSuffix("待查：价格"))
    XCTAssertFalse(found.text.contains("```"))
    XCTAssertNil(ResearchLibrary.extract("```loom-library\n{}\n```"))
    XCTAssertNil(ResearchLibrary.extract("```loom-library\n\(sample)"))

    let c = try db.create(.research, project: id, agent: .codex, model: nil)
    for turn in ["one", "two"] {
      try db.rows(
        "INSERT INTO turns(id,conversation,question,answer,status,request) VALUES(?,?,?,?,?,?)",
        [turn, c.id, "q", answer, "completed", turn])
    }
    let listed = try db.libraries()
    XCTAssertEqual(listed.map(\.id), ["turn:two"])
    XCTAssertEqual(listed.first?.conversation, c.id)
    XCTAssertEqual(try db.library("turn:one").others.count, 2)
  }

  /// The libraries kept in this repository stay readable and link to notes that exist.
  func testRepositoryLibrariesAreValid() throws {
    let docs = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("docs/research")
    let files = try FileManager.default.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)
      .filter { $0.lastPathComponent.hasSuffix(ResearchLibrary.fileSuffix) }
    XCTAssertGreaterThanOrEqual(files.count, 4)
    for file in files {
      let library = try ResearchLibrary.parse(Data(contentsOf: file))
      XCTAssertNotNil(library.own, file.lastPathComponent)
      for note in library.products.compactMap(\.note) + [library.report].compactMap({ $0 }) {
        XCTAssertTrue(FileManager.default.fileExists(atPath: docs.appendingPathComponent(note).path), note)
      }
      XCTAssertTrue(library.others.allSatisfy { $0.tags?.isEmpty == false && $0.summary?.isEmpty == false })
    }
  }

  func testBriefTravelsWithTheQuestion() {
    let brief = ResearchBrief(planFirst: true, form: .library, sources: .web, sites: "github.com")
    let text = brief.apply(to: "比较编辑器\n要开源的")
    let back = ResearchBrief.parse(text)
    XCTAssertEqual(back.question, "比较编辑器\n要开源的")
    XCTAssertEqual(back.brief, brief)
    XCTAssertEqual(ResearchBrief().apply(to: "q"), "q")
    XCTAssertEqual(ResearchBrief.parse("- 一个列表").question, "- 一个列表")
    XCTAssertFalse(ResearchBrief.parse(brief.start).brief.planFirst)
    XCTAssertEqual(ResearchBrief.parse(brief.start).brief.form, .library)
  }

  func testPromptFollowsTheBrief() {
    let plan = researchPrompt(ResearchBrief(planFirst: true, form: .library).apply(to: "q"), hasProject: true)
    XCTAssertTrue(plan.contains("Do not research yet"))
    XCTAssertFalse(plan.contains("loom-library"))
    let library = researchPrompt(ResearchBrief(form: .library, sources: .web, sites: "a.com").apply(to: "q"), hasProject: true)
    XCTAssertTrue(library.contains("loom-library/1") && library.contains("a.com"))
    XCTAssertFalse(library.contains("loom-src"))
    XCTAssertTrue(researchPrompt("q", hasProject: true).contains("loom-src"))
    XCTAssertTrue(researchPrompt("q", hasProject: false).contains("There is no project"))
  }
}

final class MarkdownOutlineTests: XCTestCase {
  func testHeadingsGetTheirTextAndUniqueSlugs() {
    let blocks = MarkdownParseCache.shared.parse("# 结论\n\ntext\n\n## 4. The `queue` limit\n\n## 结论\n")
    let headings = MarkdownOutline.headings(blocks)
    XCTAssertEqual(headings.map(\.text), ["结论", "4. The queue limit", "结论"])
    XCTAssertEqual(headings.map(\.slug), ["结论", "4-the-queue-limit", "结论-1"])
    XCTAssertEqual(headings.map(\.id), [0, 2, 3])
  }

  func testWebLinksAreListedOnceWithoutCode() {
    let links = MarkdownOutline.webLinks(
      """
      See [Docs](https://a.dev/x_(y)) and [Docs again](https://a.dev/x_(y)), https://b.dev/p. 参考 https://c.dev/q。
      [file](loom-src:src/a.swift#L1-L2) [bad](javascript:alert)
      ```sh
      curl https://hidden.dev
      ```
      """)
    XCTAssertEqual(links.map(\.url.absoluteString), ["https://a.dev/x_(y)", "https://b.dev/p", "https://c.dev/q"])
    XCTAssertEqual(links.first?.title, "Docs")
    XCTAssertEqual(links.last?.title, "c.dev/q")
  }
}

final class ConversationTitleTests: XCTestCase {
  func testTitleIsOneLineWithoutTheBrief() {
    let sent = ResearchBrief(planFirst: true, form: .library).apply(to: "对比 A 和 B\n\n我最关心：价格")
    XCTAssertEqual(ConversationTitle.from(sent), "对比 A 和 B")
    XCTAssertEqual(ConversationTitle.from("\n提交、推送与 PR\n\n- 甲\n- 乙"), "提交、推送与 PR")
    XCTAssertEqual(ConversationTitle.from("帮我看看：\nerror: x\n第三行"), "帮我看看： error: x")
    XCTAssertEqual(ConversationTitle.from("你好"), "你好")
  }
}
