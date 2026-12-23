import SwiftUI

/// Settings › Appearance: light or dark, interface font, code font and text size, with a live preview.
/// Fira Code ships with Loom and is the default for both.
struct AppearanceSettings: View {
  @AppStorage(AppearanceMode.key) private var appearance = AppearanceMode.system.rawValue
  @AppStorage(FontSettings.interfaceKey) private var interface = FontSettings.defaultInterface.rawValue
  @AppStorage(FontSettings.codeKey) private var code = FontSettings.defaultCode.rawValue
  @AppStorage(FontSettings.sizeKey) private var size = TextSize.standard.rawValue

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      VStack(spacing: 0) {
        row("外观", detail: "Loom 窗口的浅色或深色。") {
          Picker("外观", selection: $appearance) {
            ForEach(AppearanceMode.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
          }
          .labelsHidden()
          .pickerStyle(.segmented)
          .frame(width: 220, alignment: .trailing)
          .accessibilityIdentifier("appearance-mode")
        }
        divider
        row("界面字体", detail: "侧栏、标题、对话正文。中文自动使用苹方。") {
          Picker("界面字体", selection: $interface) {
            ForEach(InterfaceFont.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
          }
          .labelsHidden()
          .frame(width: 200, alignment: .trailing)
          .accessibilityIdentifier("font-interface")
        }
        divider
        row("代码字体", detail: "代码块、命令、路径和终端。") {
          Picker("代码字体", selection: $code) {
            ForEach(CodeFont.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
          }
          .labelsHidden()
          .frame(width: 200, alignment: .trailing)
          .accessibilityIdentifier("font-code")
        }
        divider
        row("字号", detail: "同时调整界面与代码。") {
          Picker("字号", selection: $size) {
            ForEach(TextSize.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
          }
          .labelsHidden()
          .pickerStyle(.segmented)
          .frame(width: 200, alignment: .trailing)
          .accessibilityIdentifier("font-size")
        }
      }
      .card()
      SectionLabel(text: "预览").padding(.leading, 4).padding(.top, 6)
      VStack(alignment: .leading, spacing: 10) {
        Text("Loom 把多个 Agent 织到一起").font(Typo.heading)
        Text("Ask Loom Agent to read main.py and explain what greet() returns. 让它读取文件并解释返回值。")
          .font(Typo.body)
          .foregroundStyle(Palette.text)
        Text(verbatim: "func greet(_ name: String) -> String { \"Hello, \\(name)!\" }  // != -> =>")
          .font(Typo.mono)
          .padding(10)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
        Text("Fira Code 随 Loom 附带，使用 SIL Open Font License 1.1。")
          .font(Typo.caption)
          .foregroundStyle(Palette.text3)
      }
      .padding(16)
      .card()
    }
  }

  private var divider: some View {
    Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 16)
  }

  private func row<Control: View>(_ title: String, detail: String, @ViewBuilder control: () -> Control)
    -> some View
  {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(Typo.uiMedium).foregroundStyle(Palette.text)
        Text(detail).font(Typo.caption).foregroundStyle(Palette.text2)
      }
      Spacer(minLength: 12)
      control()
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
  }
}
