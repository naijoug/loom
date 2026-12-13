import XCTest
@testable import LoomCore

final class MarkdownCacheTests: XCTestCase {
  func testCacheHitsAvoidReparsingAndMatchUncachedOutput() {
    let cache = MarkdownParseCache(maxEntries: 8, maxBytes: 64 * 1024)
    let samples = [
      """
      # Heading 1

      Paragraph with `inline code` and [link](https://example.com).

      - [ ] Todo item
      - [x] Done item
        continued line
      - Nested:
        1. First
        1. Second

      > [!WARNING] Watch out
      > Nested quote line

      > Plain quote

      | Name | Score | Notes |
      | :--- | :---: | ---: |
      | Alice | 10 | `a|b` |
      | Bob | 20 | ok |

      ---

      ```swift
      let x = 1
      print(x)
      ```
      """,
      // Streaming unclosed code fence
      """
      Intro paragraph.

      ```python
      def hello():
          return "streaming
      """,
      "Simple plain paragraph\nsecond line",
    ]

    for sample in samples {
      let uncached = MarkdownParser.parse(sample)
      let first = cache.parse(sample)
      let second = cache.parse(sample)
      XCTAssertEqual(first, uncached)
      XCTAssertEqual(second, uncached)
    }

    XCTAssertEqual(cache.missCount, samples.count)
    XCTAssertEqual(cache.hitCount, samples.count)
    XCTAssertEqual(cache.cachedCount, samples.count)
    XCTAssertEqual(cache.evictionCount, 0)
  }

  func testLRUEvictionRespectsEntryBoundAndRefreshesOnHit() {
    let cache = MarkdownParseCache(maxEntries: 3, maxBytes: 1024 * 1024)
    let a = "# A"
    let b = "# B"
    let c = "# C"
    let d = "# D"

    _ = cache.parse(a)  // [a]
    _ = cache.parse(b)  // [b, a]
    _ = cache.parse(c)  // [c, b, a]
    XCTAssertEqual(cache.cachedCount, 3)

    // Touch `a` so `b` becomes least recently used.
    _ = cache.parse(a)  // [a, c, b]
    XCTAssertEqual(cache.hitCount, 1)

    // Inserting `d` must evict `b`, keeping `a`, `c`, `d`.
    _ = cache.parse(d)  // [d, a, c]
    XCTAssertEqual(cache.cachedCount, 3)
    XCTAssertEqual(cache.evictionCount, 1)

    let missesBefore = cache.missCount
    _ = cache.parse(a)
    _ = cache.parse(c)
    _ = cache.parse(d)
    XCTAssertEqual(cache.missCount, missesBefore, "Recently used keys must remain cached")

    // `b` was evicted, so parsing it again must miss.
    _ = cache.parse(b)
    XCTAssertEqual(cache.missCount, missesBefore + 1)
    XCTAssertEqual(cache.cachedCount, 3)
  }

  func testByteBudgetEvictionAndOversizedBypass() {
    let cache = MarkdownParseCache(maxEntries: 100, maxBytes: 100)
    let s1 = String(repeating: "a", count: 40)
    let s2 = String(repeating: "b", count: 40)
    let s3 = String(repeating: "c", count: 40)
    let giant = String(repeating: "x", count: 200)

    _ = cache.parse(s1)
    _ = cache.parse(s2)
    XCTAssertEqual(cache.cachedBytes, 80)
    XCTAssertEqual(cache.cachedCount, 2)

    // Adding s3 exceeds 100 bytes -> s1 evicted.
    _ = cache.parse(s3)
    XCTAssertLessThanOrEqual(cache.cachedBytes, 100)
    XCTAssertEqual(cache.cachedCount, 2)

    // An oversized document (> maxBytes) still parses identically without wiping the cache.
    let parsedGiant = cache.parse(giant)
    XCTAssertEqual(parsedGiant, MarkdownParser.parse(giant))
    XCTAssertEqual(cache.cachedCount, 2)
    XCTAssertLessThanOrEqual(cache.cachedBytes, 100)
  }
}
