import AppKit
import LoomCore
import SwiftUI

/// One topic: a toolbar with the view, search and tags, then a list with its detail, or the table.
struct LibraryTopicView: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var model: LibraryModel
  let info: LibraryInfo
  let library: ResearchLibrary

  var body: some View {
    PageHeader(workspace: workspace, title: library.title, back: model.back) {
      Text(
        ["\(library.others.count) 个产品", "\(library.features.count) 个功能", library.updated.map { "更新于 " + $0 }]
          .compactMap { $0 }.joined(separator: " · ")
      )
      .font(Typo.caption).foregroundStyle(Palette.text2)
      .help(library.summary ?? "")
    } actions: {
      HStack(spacing: 6) {
        if let report = library.report, info.path != nil {
          Button("阅读报告") { model.openNote(report, title: library.title, workspace.db) }
            .buttonStyle(.loom()).accessibilityIdentifier("library-report")
        }
        if let conversation = info.conversation {
          Button("查看研究") { workspace.change(.research); workspace.select(conversation) }.buttonStyle(.loom())
        }
        Menu {
          Button("让 Agent 更新这份资料库…") { workspace.updateLibrary(info, library) }
          if let path = info.path, let root = workspace.project(info.project)?.path {
            Button("在 Finder 中显示") {
              NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: root).appendingPathComponent(path)])
            }
          } else {
            Button("存为文件…") { workspace.exportLibrary(library) }
          }
        } label: { Image(systemName: "ellipsis") }
          .menuStyle(.button).buttonStyle(.icon).menuIndicator(.hidden).fixedSize()
          .help("更新或导出").accessibilityLabel("管理资料库").accessibilityIdentifier("library-menu")
      }
    }
    toolbar
    GeometryReader { geo in
      switch model.place.tab {
      case .products: split(geo.size.width) { ProductList(model: model, library: library) } detail: {
        if let product = library.products.first(where: { $0.id == model.place.product }) {
          ProductDetail(workspace: workspace, model: model, library: library, product: product).id(product.id)
        }
      }
      case .features: split(geo.size.width) { FeatureList(model: model, library: library) } detail: {
        if let feature = library.features.first(where: { $0.id == model.place.feature }) {
          FeatureDetail(workspace: workspace, model: model, info: info, library: library, feature: feature).id(feature.id)
        }
      }
      case .table: ComparisonTable(model: model, library: library)
      }
    }
  }

  private func split<L: View, D: View>(
    _ width: CGFloat, @ViewBuilder list: () -> L, @ViewBuilder detail: () -> D
  ) -> some View {
    HStack(spacing: 0) {
      list().frame(width: min(320, max(230, width * 0.36)))
      Rectangle().fill(Palette.line).frame(width: 1)
      detail().frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private var toolbar: some View {
    HStack(spacing: 10) {
      Picker("", selection: $model.place.tab) {
        ForEach(LibraryModel.Tab.allCases, id: \.self) { Text($0.title).tag($0) }
      }
      .pickerStyle(.segmented).labelsHidden().fixedSize()
      .accessibilityIdentifier("library-tab")
      Spacer(minLength: 0)
      if model.place.tab != .products, let own = library.own {
        Toggle("只看 \(own.name) 没做全的", isOn: $model.gapsOnly)
          .toggleStyle(.checkbox).font(Typo.caption).foregroundStyle(Palette.text2)
          .accessibilityIdentifier("library-gaps")
      }
      if model.place.tab != .features {
        Menu {
          Button("全部标签") { model.tag = nil }
          Divider()
          ForEach(library.tags, id: \.self) { tag in
            Button { model.tag = tag } label: {
              if model.tag == tag { Label(tag, systemImage: "checkmark") } else { Text(tag) }
            }
          }
        } label: { Label(model.tag ?? "全部标签", systemImage: "tag") }
          .menuStyle(.button).buttonStyle(.loom(small: true)).fixedSize()
          .accessibilityIdentifier("library-tag")
      }
      SearchField(text: $model.query, prompt: model.place.tab == .products ? "搜索产品" : "搜索功能")
        .frame(minWidth: 110, maxWidth: 200)
    }
    .padding(.horizontal, 16)
    .frame(height: 46)
    .onChange(of: model.query) { model.keepSelectionListed() }
    .onChange(of: model.tag) { model.keepSelectionListed() }
    .onChange(of: model.gapsOnly) { model.keepSelectionListed() }
    .onChange(of: model.place.tab) { model.keepSelectionListed() }
    .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
  }
}
