import Foundation

/// Bounded LRU caches: a generic cost-limited cache and the parse cache the App uses so
/// long transcripts are not re-parsed on every redraw.

/// Thread-safe bounded LRU cache with both entry-count and byte/cost limits.
public final class BoundedCache<Key: Hashable, Value>: @unchecked Sendable {
  private final class Node {
    let key: Key
    var value: Value
    var cost: Int
    var prev: Node?
    var next: Node?

    init(key: Key, value: Value, cost: Int) {
      self.key = key
      self.value = value
      self.cost = cost
    }
  }

  public let maxEntries: Int
  public let maxCost: Int

  private let lock = NSLock()
  private var map = [Key: Node]()
  private var head: Node?
  private var tail: Node?
  private var currentCost = 0
  private var hits = 0
  private var misses = 0
  private var evictions = 0

  public init(maxEntries: Int, maxCost: Int = .max) {
    self.maxEntries = max(1, maxEntries)
    self.maxCost = max(1, maxCost)
  }

  public var count: Int { lock.withLock { map.count } }
  public var totalCost: Int { lock.withLock { currentCost } }
  public var hitCount: Int { lock.withLock { hits } }
  public var missCount: Int { lock.withLock { misses } }
  public var evictionCount: Int { lock.withLock { evictions } }

  public func get(_ key: Key) -> Value? {
    lock.withLock {
      guard let node = map[key] else {
        misses += 1
        return nil
      }
      hits += 1
      moveToHead(node)
      return node.value
    }
  }

  public func set(_ key: Key, value: Value, cost: Int = 1) {
    let boundedCost = max(1, cost)
    guard boundedCost <= maxCost else { return }
    lock.withLock {
      if let existing = map[key] {
        currentCost -= existing.cost
        existing.value = value
        existing.cost = boundedCost
        currentCost += boundedCost
        moveToHead(existing)
      } else {
        let node = Node(key: key, value: value, cost: boundedCost)
        map[key] = node
        insertAtHead(node)
        currentCost += boundedCost
      }
      evictIfNeeded()
    }
  }

  public func getOrInsert(_ key: Key, cost: Int = 1, compute: () -> Value) -> Value {
    if let cached = get(key) { return cached }
    let value = compute()
    set(key, value: value, cost: cost)
    return value
  }

  public func removeAll() {
    lock.withLock {
      map.removeAll()
      head = nil
      tail = nil
      currentCost = 0
      hits = 0
      misses = 0
      evictions = 0
    }
  }

  private func insertAtHead(_ node: Node) {
    node.prev = nil
    node.next = head
    head?.prev = node
    head = node
    if tail == nil { tail = node }
  }

  private func unlink(_ node: Node) {
    let prev = node.prev
    let next = node.next
    if let prev { prev.next = next } else { head = next }
    if let next { next.prev = prev } else { tail = prev }
    node.prev = nil
    node.next = nil
  }

  private func moveToHead(_ node: Node) {
    guard head !== node else { return }
    unlink(node)
    insertAtHead(node)
  }

  private func evictIfNeeded() {
    while (map.count > maxEntries || currentCost > maxCost), let oldest = tail {
      unlink(oldest)
      map.removeValue(forKey: oldest.key)
      currentCost -= oldest.cost
      evictions += 1
    }
  }
}

/// Bounded LRU cache for parsed Markdown blocks so SwiftUI re-renders during streaming
/// do not re-parse unchanged blocks on every frame.
public final class MarkdownParseCache: @unchecked Sendable {
  public static let shared = MarkdownParseCache()

  private let cache: BoundedCache<String, [MarkdownBlock]>

  public init(maxEntries: Int = 256, maxBytes: Int = 4 * 1024 * 1024) {
    self.cache = BoundedCache(maxEntries: maxEntries, maxCost: maxBytes)
  }

  public var cachedCount: Int { cache.count }
  public var cachedBytes: Int { cache.totalCost }
  public var hitCount: Int { cache.hitCount }
  public var missCount: Int { cache.missCount }
  public var evictionCount: Int { cache.evictionCount }

  public func parse(_ text: String) -> [MarkdownBlock] {
    let cost = max(1, text.utf8.count)
    return cache.getOrInsert(text, cost: cost) {
      MarkdownParser.parse(text)
    }
  }

  public func removeAll() {
    cache.removeAll()
  }
}
