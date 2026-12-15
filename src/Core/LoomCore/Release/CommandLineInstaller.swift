import Foundation

/// Links the `loom` CLI bundled in Loom.app (Contents/Helpers/loom) into a directory on PATH.
/// A symlink, not a copy, so the CLI updates together with the app. Only symlinks are ever
/// replaced or removed; a regular file at the link path is left alone.
public struct CommandLineInstaller: Sendable {
  public enum State: Equatable, Sendable {
    /// This build has no bundled CLI (for example a `swift build` binary).
    case unavailable
    case notInstalled
    case installed
    /// A symlink to some other program, such as the CLI of an older Loom.app.
    case linkedElsewhere(String)
    /// A regular file or directory that Loom will not touch.
    case occupied
  }

  public let tool: URL
  public let link: URL

  public init(tool: URL, link: URL) {
    self.tool = tool
    self.link = link
  }

  /// The CLI inside `app` (a .app bundle), linked as ~/.local/bin/loom, which needs no
  /// administrator rights.
  public static func bundled(in app: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser)
    -> CommandLineInstaller
  {
    CommandLineInstaller(
      tool: app.appendingPathComponent("Contents/Helpers/loom"),
      link: home.appendingPathComponent(".local/bin/loom"))
  }

  public var state: State {
    let fm = FileManager.default
    guard fm.isExecutableFile(atPath: tool.path) else { return .unavailable }
    guard let destination = try? fm.destinationOfSymbolicLink(atPath: link.path) else {
      var isDirectory: ObjCBool = false
      return fm.fileExists(atPath: link.path, isDirectory: &isDirectory) ? .occupied : .notInstalled
    }
    let target = URL(fileURLWithPath: destination, relativeTo: link.deletingLastPathComponent())
    return target.standardizedFileURL.resolvingSymlinksInPath().path
      == tool.standardizedFileURL.resolvingSymlinksInPath().path
      ? .installed : .linkedElsewhere(destination)
  }

  /// Creates the link. An existing symlink is replaced only when `replacing` is true.
  public func install(replacing: Bool = false) throws {
    switch state {
    case .installed: return
    case .unavailable: throw LoomError("这个版本的 Loom 没有内置命令行工具。")
    case .occupied: throw LoomError("\(link.path) 已存在且不是链接，Loom 不会覆盖它。")
    case .linkedElsewhere:
      guard replacing else { throw LoomError("\(link.path) 已指向其它程序。") }
      try FileManager.default.removeItem(at: link)
    case .notInstalled: break
    }
    try FileManager.default.createDirectory(
      at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: tool)
  }

  /// Removes the link if it points at this app's CLI.
  public func uninstall() throws {
    guard state == .installed else { return }
    try FileManager.default.removeItem(at: link)
  }

  /// Whether the link's directory is one of the entries of a PATH value.
  public func linkDirectoryIsOnPath(_ path: String?) -> Bool {
    guard let path else { return false }
    let dir = link.deletingLastPathComponent().standardizedFileURL.path
    return path.split(separator: ":").contains {
      URL(fileURLWithPath: String($0)).standardizedFileURL.path == dir
    }
  }
}
