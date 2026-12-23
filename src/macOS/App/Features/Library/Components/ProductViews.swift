import LoomCore
import SwiftUI

/// The products of a topic and everything known about the selected one.

struct ProductList: View {
  @ObservedObject var model: LibraryModel
  let library: ResearchLibrary
  var body: some View {
    let products = model.products
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 2) {
          ForEach(products) { row($0) }
          if products.isEmpty { NoMatches(text: "没有符合条件的产品") }
        }
        .padding(8)
      }
      .onAppear { if let id = model.place.product { proxy.scrollTo(id) } }
      .onChange(of: model.place.product) { _, id in if let id { proxy.scrollTo(id) } }
    }
  }

  private func row(_ product: ResearchLibrary.Product) -> some View {
    Button { model.place.product = product.id } label: {
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 6) {
          Text(product.name).font(Typo.uiMedium).lineLimit(1)
          if product.isOwn { Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(Palette.accent) }
          Spacer(minLength: 4)
          Text("\(product.presentCount)/\(library.features.count)")
            .font(Typo.caption).monospacedDigit().foregroundStyle(Palette.text3)
        }
        if let summary = product.summary {
          Text(summary).font(Typo.caption).foregroundStyle(Palette.text2)
            .lineLimit(2).multilineTextAlignment(.leading)
        }
        TagRow(tags: Array((product.tags ?? []).prefix(4)))
      }
      .padding(.vertical, 8)
    }
    .buttonStyle(RowButtonStyle(selected: model.place.product == product.id))
    .id(product.id)
    .accessibilityIdentifier("library-product-" + product.id)
  }
}

struct ProductDetail: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var model: LibraryModel
  let library: ResearchLibrary
  let product: ResearchLibrary.Product
  @State private var showsAll = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        header
        let sections = library.sections.compactMap { section -> (ResearchLibrary.Group, [ResearchLibrary.Feature])? in
          let features = section.features.filter { showsAll || product.status($0.id).present }
          return features.isEmpty ? nil : (section.group, features)
        }
        ForEach(sections, id: \.0.id) { group, features in
          VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: group.title)
            VStack(spacing: 0) {
              ForEach(Array(features.enumerated()), id: \.element.id) { index, feature in
                if index > 0 { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 38) }
                row(feature)
              }
            }
            .card()
          }
        }
      }
      .padding(20)
      .frame(maxWidth: 760, alignment: .leading)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(product.name).font(Typo.title).textSelection(.enabled)
        if let stars = product.stars {
          Label(stars.formatted(), systemImage: "star").font(Typo.caption).foregroundStyle(Palette.text2)
        }
        Spacer(minLength: 0)
      }
      if let summary = product.summary {
        Text(summary).font(Typo.ui).foregroundStyle(Palette.text2).lineSpacing(3)
          .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
      }
      TagRow(tags: product.tags ?? [])
      HStack(spacing: 8) {
        if let note = product.note, model.open?.path != nil {
          Button { model.openNote(note, title: product.name, workspace.db) } label: {
            Label("阅读笔记", systemImage: "doc.text")
          }
          .buttonStyle(.loom(small: true)).accessibilityIdentifier("library-note")
        }
        if let url = product.url.flatMap(URL.init(string:)), url.scheme?.hasPrefix("http") == true {
          Link(destination: url) { Label("打开主页", systemImage: "arrow.up.right") }
            .buttonStyle(.loom(small: true)).help(url.absoluteString)
        }
        Spacer(minLength: 0)
        Picker("", selection: $showsAll) {
          Text("具备 \(product.presentCount)").tag(false)
          Text("全部 \(library.features.count)").tag(true)
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize().controlSize(.small)
      }
    }
  }

  private func row(_ feature: ResearchLibrary.Feature) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      StatusMark(status: product.status(feature.id)).frame(width: 16)
      VStack(alignment: .leading, spacing: 5) {
        Button { model.go(feature: feature.id) } label: {
          HStack(spacing: 6) {
            Text(feature.title).font(Typo.uiMedium).multilineTextAlignment(.leading)
            Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(Palette.text3)
            Spacer(minLength: 8)
            Text("\(library.having(feature.id).count) 个产品").font(Typo.caption).foregroundStyle(Palette.text3)
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("看其他产品怎样做")
        if product.features[feature.id]?.how != nil || product.features[feature.id]?.sources != nil {
          FindingText(finding: product.features[feature.id])
        }
      }
    }
    .padding(.horizontal, 12).padding(.vertical, 10)
  }
}
