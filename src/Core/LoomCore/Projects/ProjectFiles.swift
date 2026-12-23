import Darwin
import Foundation

/// Reading a project's files without leaving the project: symbolic links are never followed.
enum ProjectFiles {
  /// Relative paths of files with the suffix in the given folders, sorted. "" is the project
  /// folder itself, without its subfolders. Hidden folders are skipped.
  static func find(suffix: String, in folders: [String], of root: URL, depth: Int = 4, limit: Int = 500) -> [String] {
    var found = [String]()
    var visited = 0
    func scan(_ relative: String, _ left: Int) {
      let folder = relative.isEmpty ? root : root.appendingPathComponent(relative)
      let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
      guard let items = try? FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles) else { return }
      for item in items {
        visited += 1
        guard visited < 20_000, found.count < limit else { return }
        guard let values = try? item.resourceValues(forKeys: keys), values.isSymbolicLink != true else { continue }
        let path = relative.isEmpty ? item.lastPathComponent : relative + "/" + item.lastPathComponent
        if values.isDirectory == true {
          if left > 0, item.lastPathComponent != "node_modules" { scan(path, left - 1) }
        } else if values.isRegularFile == true, path.hasSuffix(suffix) {
          found.append(path)
        }
      }
    }
    for folder in folders { scan(folder, folder.isEmpty ? 0 : depth) }
    return found.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
  }

  /// A UTF-8 file inside the project, up to 4 MB. Each component is resolved relative to an open
  /// directory, so a symlink swapped in during a read cannot escape the project.
  static func text(_ root: URL, path: String) throws -> String {
    let parts = path.components(separatedBy: "/")
    guard !path.contains("\0"), path.utf8.count <= 4096,
      parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." })
    else { throw LoomError("Invalid source range or path") }
    var fd = open(root.path, O_DIRECTORY | O_NOFOLLOW | O_RDONLY | O_CLOEXEC)
    guard fd >= 0 else { throw LoomError("Project unavailable") }
    defer { close(fd) }
    for (i, part) in parts.enumerated() {
      let flags = O_NOFOLLOW | O_RDONLY | O_CLOEXEC | O_NONBLOCK
      let next = openat(fd, part, i < parts.count - 1 ? flags | O_DIRECTORY : flags)
      guard next >= 0 else { throw LoomError("Source missing or outside project") }
      close(fd)
      fd = next
    }
    var info = stat()
    let limit = 4 * 1024 * 1024
    guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_size <= limit else {
      throw LoomError("Unsupported source file")
    }
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
    let data = try handle.read(upToCount: limit + 1) ?? Data()
    guard data.count <= limit, let text = String(data: data, encoding: .utf8) else {
      throw LoomError("Unsupported source encoding or size")
    }
    return text
  }
}
