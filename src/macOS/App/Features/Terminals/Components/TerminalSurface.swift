import AppKit
import LoomCore
import SwiftTerm
import SwiftUI

/// SwiftUI bridge that hosts a live SwiftTerm view for one loomd terminal session.

struct TerminalSurface: NSViewRepresentable {
  let db: DaemonClient
  let id: String
  let caret: NSColor
  let error: (String) -> Void
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeNSView(context: Context) -> NativeTerminalView {
    let v = NativeTerminalView(frame: NSRect(x: 0, y: 0, width: 640, height: 360))
    v.setAccessibilityElement(true)
    v.setAccessibilityRole(.textArea)
    v.setAccessibilityLabel("终端输入和输出")
    v.setAccessibilityIdentifier("terminal-display")
    v.nativeBackgroundColor = TerminalColors.background
    v.nativeForegroundColor = TerminalColors.foreground
    v.caretColor = caret
    v.selectedTextBackgroundColor = TerminalColors.selection
    v.font = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
    v.terminalDelegate = context.coordinator
    context.coordinator.start(v)
    return v
  }
  func updateNSView(_ nsView: NativeTerminalView, context: Context) {}
  static func dismantleNSView(_ nsView: NativeTerminalView, coordinator: Coordinator) {
    nsView.terminalDelegate = nil
    coordinator.disconnect()
  }

  final class Coordinator: TerminalViewDelegate {
    let surface: TerminalSurface
    let token = UUID().uuidString
    private let sender = DispatchQueue(label: "loom.terminal.input")
    private var senderClosed = false  // sender only
    private var inputOffset = 0  // sender only
    private var reader: Task<Void, Never>?
    private var active = true  // main thread only
    init(_ surface: TerminalSurface) { self.surface = surface }
    func start(_ view: NativeTerminalView) {
      let db = surface.db
      let id = surface.id
      let token = token
      sender.async { [self, view] in
        do {
          _ = try db.attachTerminal(id, token: token)
          DispatchQueue.main.async { [weak self, weak view] in
            guard let self, let view, self.active else { return }
            self.sizeChanged(
              source: view, newCols: view.getTerminal().cols, newRows: view.getTerminal().rows)
            view.window?.makeFirstResponder(view)
            self.reader = Task.detached { [weak self, weak view] in
              var offset = 0
              do {
                while !Task.isCancelled {
                  let page = try db.terminalOutput(id, token: token, offset: offset)
                  if Task.isCancelled { return }
                  if !page.bytes.isEmpty {
                    await MainActor.run { [weak view] in view?.display(page.bytes) }
                  }
                  offset = page.next
                  if page.exitCode != nil { return }
                }
              } catch { if !Task.isCancelled { self?.failed(error) } }
            }
          }
        } catch { self.failed(error) }
      }
    }
    private func failed(_ error: Error) {
      DispatchQueue.main.async { [weak self] in
        guard let self, self.active else { return }
        self.surface.error(error.localizedDescription)
        self.disconnect()
      }
    }
    func disconnect() {
      guard active else { return }
      active = false
      reader?.cancel()
      sender.async { [surface, token] in try? surface.db.detachTerminal(surface.id, token: token) }
    }
    func send(source: TerminalView, data: ArraySlice<UInt8>) {
      guard active else { return }
      let bytes = Data(data)
      sender.async {
        guard !self.senderClosed else { return }
        do {
          var pos = 0
          while pos < bytes.count {
            let upper = min(pos + 16384, bytes.count)
            try self.surface.db.terminalInput(
              self.surface.id, token: self.token, offset: self.inputOffset,
              data: bytes.subdata(in: pos..<upper))
            self.inputOffset += upper - pos
            pos = upper
          }
        } catch {
          self.senderClosed = true
          self.failed(error)
        }
      }
    }
    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
      guard active, newCols >= 2, newRows >= 1 else { return }
      sender.async {
        do {
          try self.surface.db.resizeTerminal(
            self.surface.id, token: self.token, columns: min(newCols, 400), rows: min(newRows, 160))
        } catch { self.failed(error) }
      }
    }
    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    func clipboardCopy(source: TerminalView, content: Data) {}
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
      guard let url = URL(string: link), let scheme = url.scheme?.lowercased(),
        ["https", "http"].contains(scheme), url.host != nil
      else { return }
      NSWorkspace.shared.open(url)
    }
  }
}
