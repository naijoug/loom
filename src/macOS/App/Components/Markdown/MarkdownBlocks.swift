import LoomCore
import SwiftUI

/// Renders parsed Markdown blocks: headings, lists, callouts and tables.

struct MarkdownBlocks: View {
  let blocks: [Markdown.Block]
  var anchor: String? = nil
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
        if let anchor, case .heading = block {
          BlockView(block: block, first: index == 0).id(AnswerText.headingID(anchor, index))
        } else {
          BlockView(block: block, first: index == 0)
        }
      }
    }
  }
}

struct BlockView: View {
  let block: Markdown.Block
  let first: Bool
  var body: some View {
    switch block {
    case .paragraph(let value):
      Text(Markdown.inline(value))
        .font(Typo.body)
        .lineSpacing(4)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    case .heading(let level, let value):
      HeadingView(level: level, text: value, first: first)
    case .list(let items):
      ListBlock(items: items)
    case .quote(let inner):
      MarkdownBlocks(blocks: inner)
        .foregroundStyle(Palette.text2)
        .padding(.leading, 14)
        .padding(.vertical, 2)
        .overlay(alignment: .leading) {
          RoundedRectangle(cornerRadius: 1.5).fill(Palette.lineStrong).frame(width: 3)
        }
    case .callout(let kind, let title, let inner):
      CalloutView(kind: kind, title: title, blocks: inner)
    case .code(let language, let code):
      CodeBlock(language: language, code: code)
    case .table(let header, let alignments, let rows):
      TableBlock(header: header, alignments: alignments.map(\.horizontalAlignment), rows: rows)
    case .rule:
      Rectangle().fill(Palette.line).frame(height: 1).padding(.vertical, 6)
    }
  }
}

struct HeadingView: View {
  let level: Int
  let text: String
  let first: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(Markdown.inline(text))
        .font(font)
        .foregroundStyle(level >= 4 ? Palette.text2 : Palette.text)
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
      if level == 1 { Rectangle().fill(Palette.line).frame(height: 1) }
    }
    .padding(.top, first ? 0 : level <= 2 ? 10 : 4)
  }
  private var font: Font {
    switch level {
    case 1: .system(size: 21, weight: .bold)
    case 2: .system(size: 17, weight: .semibold)
    case 3: .system(size: 15, weight: .semibold)
    default: .system(size: 14, weight: .semibold)
    }
  }
}

struct ListBlock: View {
  let items: [Markdown.ListItem]
  var body: some View {
    let numbers = Self.numbers(items)
    let base = items.map(\.depth).min() ?? 0
    VStack(alignment: .leading, spacing: 7) {
      ForEach(Array(items.enumerated()), id: \.offset) { index, item in
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          marker(item, number: numbers[index])
          Text(Markdown.inline(item.text))
            .font(Typo.body)
            .foregroundStyle(isDone(item) ? Palette.text3 : Palette.text)
            .strikethrough(isDone(item), color: Palette.text3)
            .lineSpacing(4)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, CGFloat(min(item.depth - base, 6)) * 22)
      }
    }
  }

  @ViewBuilder private func marker(_ item: Markdown.ListItem, number: Int) -> some View {
    switch item.marker {
    case .bullet:
      Text(["•", "◦", "▪︎"][item.depth % 3])
        .font(Typo.body.weight(.bold))
        .foregroundStyle(Palette.accent.opacity(0.8))
        .frame(width: 16, alignment: .center)
    case .number:
      Text("\(number).")
        .font(Typo.body.monospacedDigit().weight(.medium))
        .foregroundStyle(Palette.text2)
        .frame(minWidth: 20, alignment: .trailing)
    case .task(let done):
      Image(systemName: done ? "checkmark.square.fill" : "square")
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(done ? Palette.success : Palette.text3)
        .frame(width: 16)
    }
  }

  private func isDone(_ item: Markdown.ListItem) -> Bool {
    if case .task(true) = item.marker { return true }
    return false
  }

  /// Sequential numbers per nesting level; models often write "1." for every item.
  static func numbers(_ items: [Markdown.ListItem]) -> [Int] {
    var counters = [Int: Int]()
    return items.map { item in
      counters = counters.filter { $0.key <= item.depth }
      guard case .number(let n) = item.marker else {
        counters[item.depth] = nil
        return 0
      }
      let next = counters[item.depth].map { $0 + 1 } ?? n
      counters[item.depth] = next
      return next
    }
  }
}

struct CalloutView: View {
  let kind: Markdown.Callout
  let title: String
  let blocks: [Markdown.Block]
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 7) {
        Image(systemName: kind.symbol).font(.system(size: 12.5, weight: .semibold))
        Text(title).font(Typo.uiMedium)
      }
      .foregroundStyle(kind.tint)
      if !blocks.isEmpty { MarkdownBlocks(blocks: blocks) }
    }
    .padding(.leading, 16)
    .padding(.trailing, 14)
    .padding(.vertical, 12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(kind.tint.opacity(0.07))
    .overlay(alignment: .leading) { Rectangle().fill(kind.tint).frame(width: 3) }
    .clipShape(RoundedRectangle(cornerRadius: Theme.corner + 2))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.corner + 2).strokeBorder(kind.tint.opacity(0.22), lineWidth: 1)
    )
  }
}

struct TableBlock: View {
  let header: [String]
  let alignments: [HorizontalAlignment]
  let rows: [[String]]
  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
        GridRow {
          ForEach(header.indices, id: \.self) { c in
            cell(header[c], column: c, header: true, stripe: false)
          }
        }
        ForEach(rows.indices, id: \.self) { r in
          Rectangle().fill(Palette.line).frame(height: 1).gridCellUnsizedAxes(.horizontal)
          GridRow {
            ForEach(header.indices, id: \.self) { c in
              cell(rows[r][c], column: c, header: false, stripe: r % 2 == 1)
            }
          }
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: Theme.corner + 2))
      .overlay(RoundedRectangle(cornerRadius: Theme.corner + 2).strokeBorder(Palette.line, lineWidth: 1))
      .padding(1)
    }
  }

  private func cell(_ value: String, column: Int, header: Bool, stripe: Bool) -> some View {
    let alignment = Alignment(horizontal: alignments[column], vertical: .center)
    return Text(Markdown.inline(value))
      .font(header ? Typo.uiMedium : Typo.ui)
      .lineSpacing(2)
      .textSelection(.enabled)
      .frame(minWidth: 48, maxWidth: 320, alignment: alignment)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 12)
      .padding(.vertical, header ? 8 : 7)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
      .background(header ? Palette.hover : stripe ? Palette.hover.opacity(0.45) : Palette.surface)
  }
}

// MARK: - Code
