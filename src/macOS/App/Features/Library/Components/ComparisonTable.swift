import LoomCore
import SwiftUI

/// Every feature against every product. The feature names and the product names stay in view
/// while the cells scroll; a cell opens the feature.
struct ComparisonTable: View {
  @ObservedObject var model: LibraryModel
  let library: ResearchLibrary
  @State private var offset: CGFloat = 0
  @State private var hovered: String?
  private let row: CGFloat = 28
  private let column: CGFloat = 46
  private let names: CGFloat = 210
  private let header: CGFloat = 116

  var body: some View {
    let products = model.tag == nil ? (library.own.map { [$0] } ?? []) + library.others : library.products.filter { $0.isOwn || $0.tags?.contains(model.tag!) == true }
    let sections = model.sections
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 4) {
          Spacer()
          ForEach(ResearchLibrary.Status.allCases, id: \.self) { status in
            HStack(spacing: 5) {
              StatusMark(status: status, size: 10)
              Text(status.title).font(Typo.caption).foregroundStyle(Palette.text3)
            }
          }
        }
        .padding(.leading, 18).padding(.bottom, 8)
        .frame(width: names, height: header, alignment: .leading)
        Color.clear.frame(height: header)
          .overlay(alignment: .bottomLeading) {
            HStack(spacing: 0) { ForEach(products) { title($0) } }.offset(x: offset).fixedSize()
          }
          .clipped()
      }
      Rectangle().fill(Palette.line).frame(height: 1)
      ScrollView {
        if sections.isEmpty { NoMatches(text: "没有匹配的功能") }
        HStack(alignment: .top, spacing: 0) {
          VStack(alignment: .leading, spacing: 0) {
            ForEach(sections, id: \.group.id) { section in
              SectionLabel(text: section.group.title).frame(height: row, alignment: .bottomLeading).padding(.bottom, 4)
              ForEach(section.features) { feature in
                Button { model.go(feature: feature.id) } label: {
                  Text(feature.title).font(Typo.ui).lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: row)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(feature.summary.map { feature.title + "：" + $0 } ?? feature.title)
                .foregroundStyle(hovered == feature.id ? Palette.accent : Palette.text)
                .onHover { hover(feature.id, $0) }
              }
            }
          }
          .padding(.leading, 18).padding(.trailing, 8)
          .frame(width: names)
          ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 0) {
              ForEach(sections, id: \.group.id) { section in
                Color.clear.frame(height: row + 4)
                ForEach(section.features) { feature in cells(feature, products) }
              }
            }
            .background {
              GeometryReader { geo in
                Color.clear.preference(key: TableOffset.self, value: geo.frame(in: .named("table")).minX)
              }
            }
          }
          .coordinateSpace(name: "table")
          .onPreferenceChange(TableOffset.self) { value in
            MainActor.assumeIsolated { offset = value }
          }
        }
        .padding(.bottom, 20)
      }
    }
  }

  private func cells(_ feature: ResearchLibrary.Feature, _ products: [ResearchLibrary.Product]) -> some View {
    HStack(spacing: 0) {
      ForEach(products) { product in
        StatusMark(status: product.status(feature.id))
          .frame(width: column, height: row)
          .background(product.isOwn ? Palette.accentSoft : .clear)
          .help(tip(product, feature))
      }
    }
    .background(hovered == feature.id ? Palette.hover : .clear)
    .contentShape(Rectangle())
    .onHover { hover(feature.id, $0) }
    .onTapGesture { model.go(feature: feature.id) }
  }

  private func hover(_ id: String, _ inside: Bool) {
    if inside { hovered = id } else if hovered == id { hovered = nil }
  }

  private func tip(_ product: ResearchLibrary.Product, _ feature: ResearchLibrary.Feature) -> String {
    let how = product.features[feature.id]?.how?.replacingOccurrences(of: "**", with: "")
    return ["\(product.name) · \(feature.title)：\(product.status(feature.id).title)", how].compactMap { $0 }.joined(separator: "\n")
  }

  /// Product names lean so that narrow columns can carry them.
  private func title(_ product: ResearchLibrary.Product) -> some View {
    Button { model.go(product: product.id) } label: {
      Text(product.name).font(Typo.caption.weight(product.isOwn ? .semibold : .regular))
        .foregroundStyle(product.isOwn ? Palette.accent : Palette.text2)
        .lineLimit(1).truncationMode(.tail)
        .frame(width: 118, alignment: .leading)
        .rotationEffect(.degrees(-55), anchor: .bottomLeading)
        .frame(width: column, height: header, alignment: .bottomLeading)
        .offset(x: column / 2, y: -8)
    }
    .buttonStyle(.plain).help(product.name)
  }
}

private struct TableOffset: PreferenceKey {
  static let defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
