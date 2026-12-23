import LoomCore
import SwiftUI

/// What the plan page shows: the chosen project, the open task, and the plan document being read.
/// The tasks themselves are in `Workspace.tasks`, since conversations show them too.
@MainActor final class PlanModel: ObservableObject {
  enum Tab: String, CaseIterable {
    case tasks, documents
    var title: String { self == .tasks ? "任务" : "计划文档" }
  }
  struct Reading: Equatable {
    let project, path, text: String
  }

  @Published var tab = Tab.tasks
  /// Only this project's tasks; nil shows all of them.
  @Published var project: String?
  /// The task whose details are open.
  @Published var open: String?
  @Published var showsDone = false
  @Published private(set) var documents: [PlanDocument]?
  /// The open document, after the ones whose links led to it.
  @Published private(set) var trail = [Reading]()
  @Published private(set) var loading = false
  @Published var failure: String?
  private var listing: Task<Void, Never>?
  private var opening: Task<Void, Never>?

  var reading: Reading? { trail.last }

  /// Lists the documents again and rereads the open one, keeping the user's place.
  func refresh(_ project: String?, _ db: DaemonClient?) {
    listing?.cancel()
    guard let db, let project else {
      documents = nil
      trail = []
      return
    }
    if reading?.project != project { trail = [] }
    let current = reading
    loading = true
    listing = Task {
      do {
        let (list, text) = try await Task.detached(priority: .userInitiated) {
          (try db.planDocuments(project), current.flatMap { try? db.planDocument(project, path: $0.path) })
        }.value
        guard !Task.isCancelled else { return }
        if documents != list { documents = list }
        if let current, let text, text != current.text, reading == current {
          trail[trail.count - 1] = Reading(project: project, path: current.path, text: text)
        }
        if reading == nil, let first = list.first { read(first.path, in: project, db) }
        failure = nil
      } catch {
        guard !Task.isCancelled else { return }
        documents = []
        failure = error.localizedDescription
      }
      loading = false
    }
  }

  /// `following` keeps the current document to go back to.
  func read(_ path: String, in project: String, following: Bool = false, _ db: DaemonClient?) {
    guard let db else { return }
    opening?.cancel()
    opening = Task {
      do {
        let text = try await Task.detached(priority: .userInitiated) { try db.planDocument(project, path: path) }.value
        guard !Task.isCancelled else { return }
        let next = Reading(project: project, path: path, text: text)
        trail = following ? trail + [next] : [next]
        failure = nil
      } catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }
  }

  func back() { if trail.count > 1 { trail.removeLast() } }

  /// A relative link in the open document, as a path in the project.
  func target(of url: URL) -> String? {
    guard let reading else { return nil }
    let folder = (reading.path as NSString).deletingLastPathComponent
    let raw = url.path(percentEncoded: false)
    guard !raw.hasPrefix("/") else { return nil }
    var parts = folder.split(separator: "/").map(String.init)
    for part in raw.split(separator: "/") {
      switch part {
      case ".": continue
      case "..":
        if parts.isEmpty { return nil }
        parts.removeLast()
      default: parts.append(String(part))
      }
    }
    return parts.joined(separator: "/")
  }
}
