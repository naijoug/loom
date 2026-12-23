import LoomCore
import SwiftUI

/// Popup of matching project files while the user types an @ reference.

/// Bounded workspace-scoped `@` file reference suggestion popup above the composer.
struct FileReferencePopup: View {
  let query: FileReferenceQuery
  let candidates: [ProjectFileCandidate]
  let truncated: Bool
  /// Row that Return picks.
  let highlighted: Int
  let onSelect: (ProjectFileCandidate) -> Void
  let onDismiss: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 6) {
        Image(systemName: "doc.text.magnifyingglass")
          .font(.system(size: 10.5, weight: .semibold))
          .foregroundStyle(Palette.text3)
        Text(query.query.isEmpty ? "引用项目文件" : "匹配 @\(query.query)")
          .font(Typo.caption.weight(.semibold))
          .foregroundStyle(Palette.text2)
        if truncated {
          Text("仅索引前 \(ProjectFileIndex.defaultMaxIndexedFiles) 项")
            .font(Typo.caption)
            .foregroundStyle(Palette.text3)
        }
        Spacer(minLength: 8)
        Text("↑↓ 选择 · ↩ 插入 · esc 关闭").font(Typo.caption).foregroundStyle(Palette.text3)
        Button(action: onDismiss) {
          Image(systemName: "xmark")
        }
        .buttonStyle(IconButtonStyle(size: 20))
        .help("关闭文件建议")
        .accessibilityLabel("关闭文件建议")
      }
      .padding(.horizontal, 8)
      .padding(.top, 4)

      if candidates.isEmpty {
        Text("没有匹配的项目文件")
          .font(Typo.caption)
          .foregroundStyle(Palette.text3)
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
      } else {
        VStack(spacing: 2) {
          ForEach(Array(candidates.enumerated()), id: \.element.id) { index, candidate in
            Button {
              onSelect(candidate)
            } label: {
              HStack(spacing: 8) {
                Image(systemName: "doc.text")
                  .font(.system(size: 11))
                  .foregroundStyle(Palette.text3)
                  .frame(width: 16)
                Text(candidate.fileName)
                  .font(Typo.monoSmall.weight(.medium))
                  .foregroundStyle(Palette.text)
                  .lineLimit(1)
                if !candidate.directory.isEmpty {
                  Text(candidate.directory)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.text3)
                    .lineLimit(1)
                    .truncationMode(.head)
                }
                Spacer(minLength: 6)
              }
            }
            .buttonStyle(RowButtonStyle(selected: index == highlighted))
            .accessibilityIdentifier("file-ref-\(candidate.relativePath)")
          }
        }
      }
    }
    .padding(6)
    .background(Palette.elevated, in: RoundedRectangle(cornerRadius: Theme.cardCorner))
    .overlay(
      RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.lineStrong, lineWidth: 1)
    )
    .shadow(color: .black.opacity(0.08), radius: 10, y: 3)
    .accessibilityIdentifier("file-reference-popup")
  }
}
