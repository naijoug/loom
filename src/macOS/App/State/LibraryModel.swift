import AppKit
import LoomCore
import SwiftUI

/// What the library page shows: the topics found, the open one, and the product or feature the
/// user is reading, with the steps that led there.
@MainActor final class LibraryModel: ObservableObject {
  enum Tab: String, CaseIterable {
    case products, features, table
    var title: String {
      switch self {
      case .products: "产品"
      case .features: "功能"
      case .table: "对照表"
      }
    }
  }
  struct Place: Equatable {
    var tab = Tab.products
    var product: String?
    var feature: String?
  }
  /// A note or report opened from a library.
  struct Note: Identifiable {
    let id = UUID()
    /// Relative to the library file.
    let path: String
    let title: String
    let text: String
  }

  @Published private(set) var topics: [LibraryInfo]?
  @Published private(set) var open: LibraryInfo?
  @Published private(set) var library: ResearchLibrary?
  @Published private(set) var loading = false
  @Published var failure: String?
  @Published var place = Place()
  /// The open note, after the ones whose links led to it.
  @Published var notes = [Note]()
  @Published var query = ""
  @Published var tag: String?
  /// Features tab: only what the user's own product lacks.
  @Published var gapsOnly = false
  private var trail = [Place]()
  private var search: Task<Void, Never>?
  /// Apart from the search: the page searches when it appears, which must not stop a library from opening.
  private var opening: Task<Void, Never>?

  func refresh(_ db: DaemonClient?) {
    guard let db else { return }
    search?.cancel()
    loading = true
    let current = open?.id
    search = Task {
      do {
        let found = try await Task.detached(priority: .userInitiated) { () -> ([LibraryInfo], ResearchLibrary?) in
          let all = try db.libraries()
          return (all, try current.flatMap { id in all.contains { $0.id == id } ? try db.library(id) : nil })
        }.value
        guard !Task.isCancelled else { return }
        if topics != found.0 { topics = found.0 }
        if let current, open?.id == current {
          if let next = found.1 { if next != library { library = next } } else { close() }
        }
        failure = nil
      } catch {
        if !Task.isCancelled { failure = error.localizedDescription }
      }
      if !Task.isCancelled { loading = false }
    }
  }

  func show(_ topic: LibraryInfo, _ db: DaemonClient?) {
    guard topic.problem == nil else { return }
    show(id: topic.id, info: topic, db)
  }

  /// Opens an answer's library; an earlier answer of a conversation is not in the list itself.
  func show(id: String, conversation: String?, feature: String? = nil, _ db: DaemonClient?) {
    show(id: id, info: topics?.first { $0.id == id }, conversation: conversation, feature: feature, db)
  }

  private func show(id: String, info: LibraryInfo?, conversation: String? = nil, feature: String? = nil, _ db: DaemonClient?) {
    guard let db else { return }
    opening?.cancel()
    opening = Task {
      do {
        let (next, listed) = try await Task.detached(priority: .userInitiated) {
          // Opened from a task or an answer, the list may not have been read yet.
          (try db.library(id), try info ?? db.libraries().first { $0.id == id })
        }.value
        guard !Task.isCancelled else { return }
        reset()
        library = next
        open = listed ?? LibraryInfo(id: id, library: next, conversation: conversation)
        place.product = next.others.first?.id
        place.feature = next.sections.first?.features.first?.id
        if let feature, next.features.contains(where: { $0.id == feature }) {
          place.tab = .features
          place.feature = feature
        }
        failure = nil
      } catch {
        if !Task.isCancelled { failure = error.localizedDescription }
      }
    }
  }

  func close() {
    opening?.cancel()
    reset()
    open = nil
    library = nil
  }

  private func reset() {
    trail = []
    place = Place()
    query = ""
    tag = nil
    gapsOnly = false
  }

  /// Goes to a product or feature from somewhere else, so Back returns there.
  func go(product: String) { step { $0.tab = .products; $0.product = product } }
  func go(feature: String) { step { $0.tab = .features; $0.feature = feature } }
  private func step(_ change: (inout Place) -> Void) {
    var next = place
    change(&next)
    guard next != place else { return }
    trail.append(place)
    // The target must be in the list the user lands on.
    query = ""
    tag = nil
    gapsOnly = false
    place = next
  }
  /// The previous product or feature, or the list of topics.
  func back() {
    if let last = trail.popLast() { place = last } else { close() }
  }

  func openNote(_ path: String, title: String, _ db: DaemonClient?) {
    guard let db, let id = open?.id else { return }
    Task {
      do {
        let text = try await Task.detached(priority: .userInitiated) { try db.libraryNote(id, path: path) }.value
        notes.append(Note(path: path, title: title, text: text))
      } catch { if notes.isEmpty { failure = error.localizedDescription } else { NSSound.beep() } }
    }
  }

  /// A link inside the open note to another file, given relative to that note.
  func follow(_ url: URL, _ db: DaemonClient?) {
    guard let note = notes.last else { return }
    let target = url.path(percentEncoded: false)
    let folder = (note.path as NSString).deletingLastPathComponent
    let path = folder.isEmpty ? target : folder + "/" + target
    openNote(path, title: ((target as NSString).lastPathComponent as NSString).deletingPathExtension, db)
  }

  // MARK: Filters

  /// After a filter changes, the detail shows something that is still in the list.
  func keepSelectionListed() {
    switch place.tab {
    case .products:
      let shown = products
      if !shown.contains(where: { $0.id == place.product }), let first = shown.first { place.product = first.id }
    case .features:
      let shown = sections.flatMap(\.features)
      if !shown.contains(where: { $0.id == place.feature }), let first = shown.first { place.feature = first.id }
    case .table: break
    }
  }

  var products: [ResearchLibrary.Product] {
    guard let library else { return [] }
    let text = query.trimmingCharacters(in: .whitespaces)
    return ((library.own.map { [$0] } ?? []) + library.others).filter { product in
      (tag == nil || product.tags?.contains(tag!) == true)
        && (text.isEmpty
          || ([product.name, product.summary ?? ""] + (product.tags ?? [])).contains {
            $0.localizedCaseInsensitiveContains(text)
          })
    }
  }

  var sections: [(group: ResearchLibrary.Group, features: [ResearchLibrary.Feature])] {
    guard let library else { return [] }
    let text = query.trimmingCharacters(in: .whitespaces)
    return library.sections.map { section in
      (section.group, section.features.filter { feature in
        (!gapsOnly || library.own?.status(feature.id) != .yes)
          && (text.isEmpty
            || [feature.title, feature.summary ?? "", feature.id].contains { $0.localizedCaseInsensitiveContains(text) })
      })
    }.filter { !$0.features.isEmpty }
  }
}
