import Foundation

/// loomd's methods for managing the conversation list: rename, pin, archive, delete and search.
extension DaemonHost {
  /// `conversation.search`; it needs no receipt.
  func searchConversations(_ p: Fields) throws -> Any {
    try wireValue(
      db.search(
        p.field("query"), kind: p["kind"].flatMap(Kind.init(rawValue:)),
        limit: Int(p["limit"] ?? "") ?? 40))
  }

  /// Runs under the command lock inside the receipt's transaction. `cleanup` receives work to do
  /// after the commit: file removal must not happen for a delete that rolled back.
  func dispatchConversationWrite(
    _ method: String, _ p: Fields, cleanup: inout (() -> Void)?
  ) throws -> Any? {
    let id = try p.field("id")
    func flag(_ key: String) -> Bool? { p[key].map { $0 == "1" } }
    switch method {
    case "conversation.rename": return try wireValue(db.rename(id, title: p.field("title")))
    case "conversation.mark":
      return try wireValue(db.mark(id, pinned: flag("pinned"), archived: flag("archived")))
    case "conversation.delete":
      guard conversationRuns[id] == nil else { throw LoomError("对话正在运行，请先停止再删除。") }
      let files = try db.delete(conversation: id)
      cleanup = { [broker] in
        broker.clearSessionRules(id)
        files()
      }
      lastEnvironment[id] = nil
      lastInteractive[id] = nil
      return true
    default: return nil
    }
  }
}

extension DaemonClient {
  private static let manage: Set<String> = ["conversationManage"]

  @discardableResult
  public func rename(_ id: String, title: String) throws -> Conversation {
    try rpc(
      "conversation.rename", ["id": id, "title": title, "request": UUID().uuidString],
      requiring: Self.manage)
  }
  /// Pins, unpins, archives or unarchives; nil leaves a mark as it is.
  @discardableResult
  public func mark(_ id: String, pinned: Bool? = nil, archived: Bool? = nil) throws -> Conversation {
    var p = ["id": id, "request": UUID().uuidString]
    if let pinned { p["pinned"] = pinned ? "1" : "0" }
    if let archived { p["archived"] = archived ? "1" : "0" }
    return try rpc("conversation.mark", p, requiring: Self.manage)
  }
  /// Permanently deletes the conversation and its history; project files stay.
  public func delete(conversation id: String) throws {
    let _: Bool = try rpc(
      "conversation.delete", ["id": id, "request": UUID().uuidString], requiring: Self.manage)
  }
  /// Searches titles, questions and answers, archived conversations included.
  public func search(_ query: String, kind: Kind? = nil, limit: Int = 40) throws -> [ConversationMatch] {
    var p = ["query": query, "limit": String(limit)]
    p["kind"] = kind?.rawValue
    return try rpc("conversation.search", p, requiring: Self.manage)
  }
}
