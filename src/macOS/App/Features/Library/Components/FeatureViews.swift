import LoomCore
import SwiftUI

/// The features of a topic and how each product does the selected one.

struct FeatureList: View {
  @ObservedObject var model: LibraryModel
  let library: ResearchLibrary
  var body: some View {
    let sections = model.sections
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 1) {
          ForEach(sections, id: \.group.id) { section in
            SectionLabel(text: section.group.title)
              .padding(.horizontal, 10).padding(.top, 12).padding(.bottom, 4)
            ForEach(section.features) { row($0) }
          }
          if sections.isEmpty { NoMatches(text: model.gapsOnly && model.query.isEmpty ? "都做到了" : "没有匹配的功能") }
        }
        .padding(.horizontal, 8).padding(.bottom, 8)
      }
      .onAppear { if let id = model.place.feature { proxy.scrollTo(id) } }
      .onChange(of: model.place.feature) { _, id in if let id { proxy.scrollTo(id) } }
    }
  }

  private func row(_ feature: ResearchLibrary.Feature) -> some View {
    Button { model.place.feature = feature.id } label: {
      HStack(spacing: 8) {
        if let own = library.own { StatusMark(status: own.status(feature.id), size: 11).help("\(own.name)：\(own.status(feature.id).title)") }
        Text(feature.title).lineLimit(1)
        Spacer(minLength: 6)
        Text("\(library.having(feature.id).count)").font(Typo.caption).monospacedDigit().foregroundStyle(Palette.text3)
          .help("具备它的产品数")
      }
    }
    .buttonStyle(RowButtonStyle(selected: model.place.feature == feature.id))
    .id(feature.id)
    .accessibilityIdentifier("library-feature-" + feature.id)
  }
}

struct FeatureDetail: View {
  @ObservedObject var workspace: Workspace
  @ObservedObject var model: LibraryModel
  let info: LibraryInfo
  let library: ResearchLibrary
  let feature: ResearchLibrary.Feature

  private func products(_ status: ResearchLibrary.Status) -> [ResearchLibrary.Product] {
    library.others.filter { $0.status(feature.id) == status }
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        VStack(alignment: .leading, spacing: 8) {
          Text(feature.title).font(Typo.title).textSelection(.enabled)
          Text(
            [feature.summary, "\(library.others.count) 个产品中 \(library.having(feature.id).count) 个有"]
              .compactMap { $0 }.joined(separator: " · ")
          )
          .font(Typo.ui).foregroundStyle(Palette.text2)
          HStack(spacing: 8) {
            Button { workspace.studyFeature(feature, in: library, info) } label: {
              Label("深入研究", systemImage: "doc.text.magnifyingglass")
            }
            .buttonStyle(.loom(small: true)).accessibilityIdentifier("library-study")
            if workspace.tasksSupported {
              let task = workspace.task(for: feature, in: info)
              Button { if let task { workspace.showTask(task.id) } else { workspace.planFeature(feature, in: library, info) } } label: {
                Label(task == nil ? "加入计划" : "已在计划中", systemImage: task == nil ? "plus" : "checklist")
              }
              .buttonStyle(.loom(small: true)).accessibilityIdentifier("library-plan")
            }
          }
          .padding(.top, 2)
        }
        if let own = library.own {
          card(own).overlay {
            RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.accent.opacity(0.4), lineWidth: 1)
          }
        }
        ForEach([ResearchLibrary.Status.yes, .partial], id: \.self) { status in
          let items = products(status)
          if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
              SectionLabel(text: "\(status.title) · \(items.count)")
              ForEach(items) { card($0) }
            }
          }
        }
        ForEach([ResearchLibrary.Status.no, .unknown], id: \.self) { status in
          let items = products(status)
          if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
              SectionLabel(text: "\(status.title) · \(items.count)")
              // A reason for leaving it out is worth reading; the rest are only names.
              ForEach(items.filter { $0.features[feature.id]?.how != nil }) { card($0) }
              FlowLayout(spacing: 6) {
                ForEach(items.filter { $0.features[feature.id]?.how == nil }) { product in
                  Button(product.name) { model.go(product: product.id) }.buttonStyle(.loom(.ghost, small: true))
                }
              }
            }
          }
        }
      }
      .padding(20)
      .frame(maxWidth: 760, alignment: .leading)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func card(_ product: ResearchLibrary.Product) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      Button { model.go(product: product.id) } label: {
        HStack(spacing: 7) {
          StatusMark(status: product.status(feature.id))
          Text(product.name).font(Typo.uiMedium)
          Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(Palette.text3)
          Spacer(minLength: 8)
          Text((product.tags ?? []).prefix(3).joined(separator: " · ")).font(Typo.caption).foregroundStyle(Palette.text3).lineLimit(1)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      FindingText(finding: product.features[feature.id])
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .card()
  }
}
