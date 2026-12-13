import Foundation
import XCTest
@testable import LoomCore

final class ProjectFileIndexTests: XCTestCase {
  private var root: URL!
  private var outside: URL!

  override func setUpWithError() throws {
    let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    root = base.appendingPathComponent("workspace")
    outside = base.appendingPathComponent("outside")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: root.deletingLastPathComponent())
  }

  private func write(_ rel: String, in base: URL? = nil) throws {
    let url = (base ?? root).appendingPathComponent(rel)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("sample\n".utf8).write(to: url)
  }

  func testScanIgnoresExcludedDirsAndSymlinkEscapes() throws {
    try write("README.md")
    try write("src/Core/Store.swift")
    try write("src/macOS/Composer.swift")
    try write(".git/config")
    try write("node_modules/pkg/index.js")
    try write(".build/debug/app")
    try write("secret.txt", in: outside)

    // Create symlink pointing outside workspace and symlink loop inside workspace.
    try FileManager.default.createSymbolicLink(
      at: root.appendingPathComponent("escape.txt"),
      withDestinationURL: outside.appendingPathComponent("secret.txt"))
    try FileManager.default.createSymbolicLink(
      at: root.appendingPathComponent("src/loop"),
      withDestinationURL: root)

    let index = ProjectFileIndex.scan(root: root)
    XCTAssertEqual(index.files, ["README.md", "src/Core/Store.swift", "src/macOS/Composer.swift"])
    XCTAssertFalse(index.truncated)
  }

  func testScanRespectsMaxFilesAndFilterCandidateLimit() throws {
    for i in 0..<25 {
      try write(String(format: "dir/file_%02d.swift", i))
    }

    let cappedScan = ProjectFileIndex.scan(root: root, maxFiles: 10)
    XCTAssertEqual(cappedScan.files.count, 10)
    XCTAssertTrue(cappedScan.truncated)

    let fullScan = ProjectFileIndex.scan(root: root)
    let candidates = fullScan.filter(query: "file", limit: 6)
    XCTAssertEqual(candidates.count, 6)

    // Empty query returns bounded shallow-first candidates.
    let emptyCandidates = fullScan.filter(query: "", limit: 5)
    XCTAssertEqual(emptyCandidates.count, 5)
  }

  func testQueryDetectionRankingAndInsertion() throws {
    let index = ProjectFileIndex(
      rootPath: "/repo",
      files: [
        "README.md",
        "src/Core/LoomCore/Store.swift",
        "src/Core/LoomCore/TurnQueue.swift",
        "src/macOS/App/Composer.swift",
        "docs/My Notes.md",
      ])

    // Valid `@` tokens at start, after whitespace, and after opening delimiter.
    XCTAssertEqual(FileReferenceQuery.detect(in: "@")?.query, "")
    XCTAssertEqual(FileReferenceQuery.detect(in: "Inspect @Store")?.query, "Store")
    XCTAssertEqual(FileReferenceQuery.detect(in: "Check (@src/Core")?.query, "src/Core")

    // Must ignore emails, trailing spaces, and path traversal.
    XCTAssertNil(FileReferenceQuery.detect(in: "mail user@example.com"))
    XCTAssertNil(FileReferenceQuery.detect(in: "Inspect @Store.swift "))
    XCTAssertNil(FileReferenceQuery.detect(in: "Inspect @../secret"))
    XCTAssertNil(FileReferenceQuery.detect(in: "Inspect @/etc/passwd"))

    // Ranking puts filename prefix ahead of deeper path matches.
    let ranked = index.filter(query: "store")
    XCTAssertEqual(ranked.first?.relativePath, "src/Core/LoomCore/Store.swift")
    XCTAssertEqual(ranked.first?.fileName, "Store.swift")
    XCTAssertEqual(ranked.first?.directory, "src/Core/LoomCore")

    // Subsequence match works for shorthand typing.
    let subseq = index.filter(query: "tq")
    XCTAssertEqual(subseq.first?.relativePath, "src/Core/LoomCore/TurnQueue.swift")

    // Insertion replaces only the active `@query` token and preserves surrounding text.
    let draft = "Please check @sto and explain"
    let cursor = draft.range(of: "@sto")!.upperBound
    let detected = try XCTUnwrap(FileReferenceQuery.detect(in: draft, cursor: cursor))
    let inserted = ProjectFileIndex.insert(
      "src/Core/LoomCore/Store.swift", into: draft, replacing: detected)
    XCTAssertEqual(inserted, "Please check @src/Core/LoomCore/Store.swift  and explain")

    // Paths containing spaces are cleanly quoted.
    let spaceDraft = "Read @My"
    let spaceQuery = try XCTUnwrap(FileReferenceQuery.detect(in: spaceDraft))
    let insertedSpace = ProjectFileIndex.insert(
      "docs/My Notes.md", into: spaceDraft, replacing: spaceQuery)
    XCTAssertEqual(insertedSpace, "Read @\"docs/My Notes.md\" ")
  }
}
