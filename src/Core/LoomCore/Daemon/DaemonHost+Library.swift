import Foundation

/// loomd's read-only `library.*` methods and their client side. They read project files, so they
/// run without the command lock.
extension DaemonHost {
  func dispatchLibrary(_ method: String, _ p: Fields) throws -> Any? {
    switch method {
    case "library.list": return try wireValue(db.libraries())
    case "library.get": return try wireValue(db.library(p.field("library")))
    case "library.note": return try db.libraryNote(p.field("library"), path: p.field("path"))
    default: return nil
    }
  }
}

extension DaemonClient {
  private static let library: Set<String> = ["library"]
  /// Product libraries in the user's projects and Research answers.
  public func libraries() throws -> [LibraryInfo] {
    try rpc("library.list", [:], requiring: Self.library)
  }
  public func library(_ id: String) throws -> ResearchLibrary {
    try rpc("library.get", ["library": id], requiring: Self.library)
  }
  public func libraryNote(_ id: String, path: String) throws -> String {
    try rpc("library.note", ["library": id, "path": path], requiring: Self.library)
  }
}
