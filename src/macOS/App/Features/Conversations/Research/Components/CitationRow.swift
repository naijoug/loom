import AppKit
import LoomCore
import SwiftUI

/// A single citation line that opens the cited source lines.

/// Numbered reference: file, line range and verification state.
struct CitationRow: View {
  let number: Int
  let ref: Citation
  let active: Bool
  let open: () -> Void
  var body: some View {
    Button(action: open) {
      HStack(spacing: 8) {
        Text("\(number)")
          .font(Typo.monoSmall.weight(.semibold))
          .foregroundStyle(active ? .white : Palette.accent)
          .frame(width: 20, height: 18)
          .background(active ? Palette.accent : Palette.accentSoft, in: RoundedRectangle(cornerRadius: 4))
        Text(ref.path).font(Typo.monoSmall).lineLimit(1).truncationMode(.head)
        Text(range).font(Typo.monoSmall).foregroundStyle(Palette.text3)
        Spacer(minLength: 6)
        if !ref.verified {
          Label("未校验", systemImage: "exclamationmark.triangle.fill")
            .font(Typo.caption)
            .foregroundStyle(Palette.warning)
        }
        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
          .foregroundStyle(Palette.text3)
      }
    }
    .buttonStyle(RowButtonStyle(selected: active))
    .help(ref.verified ? "在右侧查看源码" : "引用未通过校验")
  }
  private var range: String {
    ref.firstLine == ref.lastLine ? "L\(ref.firstLine)" : "L\(ref.firstLine)–\(ref.lastLine)"
  }
}
