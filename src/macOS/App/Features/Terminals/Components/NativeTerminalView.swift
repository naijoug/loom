import AppKit
import SwiftTerm

// SwiftTerm view subclass used by the terminal page: forwards keystrokes and resizes to a
// loomd-hosted PTY session instead of a local process. Also compiled into LoomUITests.

final class NativeTerminalView: TerminalView {
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window != nil {
      DispatchQueue.main.async { [weak self] in
        guard let self, let window = self.window else { return }
        window.makeFirstResponder(self)
      }
    }
  }
  override func accessibilityValue() -> Any? {
    String(decoding: getTerminal().getBufferAsData(), as: UTF8.self)
  }
  private var applyingOutput = false
  func display(_ bytes: Data) {
    applyingOutput = true
    defer { applyingOutput = false }
    feed(byteArray: Array(bytes)[...])
  }
  // SwiftTerm 1.10 forwards committed strings; AppKit also supplies attributed
  // candidates and asks for the marked range while an input method is composing.
  private let composition = NSTextField(labelWithString: "")
  private var selectionInMark = NSRange(location: 0, length: 0)
  override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
    let text = (string as? NSAttributedString)?.string ?? string as? String ?? ""
    if text.isEmpty {
      unmarkText()
      return
    }
    composition.stringValue = text
    composition.font = font
    composition.drawsBackground = true
    composition.backgroundColor = .textBackgroundColor
    composition.textColor = .textColor
    selectionInMark = NSIntersectionRange(
      selectedRange, NSRange(location: 0, length: (text as NSString).length))
    if composition.superview == nil { addSubview(composition) }
    composition.sizeToFit()
    if let window {
      let rect = super.firstRect(forCharacterRange: selectedRange, actualRange: nil)
      composition.setFrameOrigin(convert(window.convertFromScreen(rect), from: nil).origin)
    }
  }
  override func unmarkText() {
    composition.removeFromSuperview()
    composition.stringValue = ""
  }
  override func hasMarkedText() -> Bool { !composition.stringValue.isEmpty }
  override func markedRange() -> NSRange {
    hasMarkedText()
      ? NSRange(location: 0, length: (composition.stringValue as NSString).length)
      : NSRange(location: NSNotFound, length: 0)
  }
  override func selectedRange() -> NSRange {
    hasMarkedText() ? selectionInMark : super.selectedRange()
  }
  override func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?)
    -> NSAttributedString?
  {
    guard hasMarkedText(), range.location != NSNotFound else { return nil }
    let available = NSIntersectionRange(markedRange(), range)
    actualRange?.pointee = available
    return composition.attributedStringValue.attributedSubstring(from: available)
  }
  override func insertText(_ string: Any, replacementRange: NSRange) {
    unmarkText()
    super.insertText(
      (string as? NSAttributedString)?.string ?? string, replacementRange: replacementRange)
  }
  override func send(source: Terminal, data: ArraySlice<UInt8>) {
    // The authoritative emulator already replied to these escape sequences.
    if !applyingOutput { super.send(source: source, data: data) }
  }
}
