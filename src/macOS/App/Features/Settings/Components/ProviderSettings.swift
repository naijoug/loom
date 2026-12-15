import LoomCore
import SwiftUI

/// Model providers for the Loom Agent: list, inline editor with presets, test and delete.
/// Keys are sent once to loomd and never read back; rows only show where a key comes from.
struct ProviderSettings: View {
  @ObservedObject var workspace: Workspace
  @State private var providers = [ModelProvider]()
  @State private var editing: ModelProvider?
  @State private var isNew = false
  @State private var feedback = [String: String]()
  @State private var busy = Set<String>()
  @State private var failure = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        SectionLabel(text: "模型服务商 · LOOM AGENT")
        Spacer()
        Button {
          startNew(ModelProvider.presets[0])
        } label: {
          Label("添加服务商", systemImage: "plus")
        }
        .buttonStyle(.loom(small: true))
        .disabled(editing != nil)
        .accessibilityIdentifier("add-provider")
      }
      .padding(.leading, 4)
      .padding(.top, 8)
      if let draft = editing {
        ProviderEditor(
          draft: draft, isNew: isNew, taken: Set(providers.map(\.id)),
          presets: { startNew($0) }
        ) { provider, key, test in
          try await save(provider, key: key, test: test)
        } close: {
          withAnimation(.snappy(duration: 0.2)) { editing = nil }
        }
        .id(draft.id + (isNew ? "-new" : ""))
      }
      if !failure.isEmpty { NoticeBanner(text: failure, tint: Palette.danger) }
      VStack(spacing: 0) {
        ForEach(Array(providers.enumerated()), id: \.element.id) { index, p in
          if index > 0 { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 16) }
          row(p)
        }
        if providers.isEmpty {
          VStack(alignment: .leading, spacing: 6) {
            Text("还没有服务商").font(Typo.heading)
            Text("添加 DeepSeek、OpenAI、Gemini、Anthropic 的 API Key，或本机中转、Ollama 的地址，就能在 Chat 和 Research 里选用 Loom Agent。")
              .font(Typo.caption).foregroundStyle(Palette.text2)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(16)
        }
      }
      .card()
      Text("Loom Agent 是 Loom 自带的 Agent：在 loomd 里直接调用模型，工具为读文件、搜索、编辑、写文件和运行命令，审批沿用输入框的权限档位。Key 只存在本机资料目录的私有文件（0600）。")
        .font(Typo.caption).foregroundStyle(Palette.text3)
        .padding(.leading, 4)
    }
    .task { await reload() }
  }

  private func row(_ p: ModelProvider) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 8) {
            Text(p.name).font(Typo.heading).foregroundStyle(Palette.text)
            StatusPill(text: keyLabel(p), tint: keyReady(p) ? Palette.success : Palette.warning)
          }
          Text(p.api.label + " · " + p.baseURL)
            .font(Typo.monoSmall).foregroundStyle(Palette.text3)
            .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
          Text(p.defaultModel.map { "默认模型 · \(p.id)/\($0)" } ?? "未设默认模型，在输入框下方选择")
            .font(Typo.caption).foregroundStyle(Palette.text2)
        }
        Spacer(minLength: 8)
        if busy.contains(p.id) { ProgressView().controlSize(.small) }
        Button("测试") { test(p) }
          .buttonStyle(.loom(.ghost, small: true))
          .disabled(busy.contains(p.id))
        Menu {
          Button("编辑…") {
            isNew = false
            withAnimation(.snappy(duration: 0.2)) { editing = p }
          }
          Divider()
          Button("删除", role: .destructive) { delete(p) }
        } label: {
          Image(systemName: "ellipsis")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Palette.text2)
            .frame(width: 28, height: 28)
            .background(Palette.hover, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityIdentifier("provider-options-" + p.id)
      }
      if let note = feedback[p.id] {
        Text(note)
          .font(Typo.ui).foregroundStyle(Palette.text).textSelection(.enabled)
          .padding(.horizontal, 10).padding(.vertical, 7)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
  }

  private func keyReady(_ p: ModelProvider) -> Bool { p.hasKey || p.isLocal || p.keyEnv != nil }
  private func keyLabel(_ p: ModelProvider) -> String {
    if p.hasKey { return "Key 已保存" }
    if let env = p.keyEnv { return "$" + env }
    return p.isLocal ? "本机无需 Key" : "缺少 Key"
  }

  private func startNew(_ preset: ModelProvider.Preset) {
    let taken = Set(providers.map(\.id))
    var id = preset.id
    var n = 2
    while taken.contains(id) {
      id = preset.id + "-\(n)"
      n += 1
    }
    isNew = true
    withAnimation(.snappy(duration: 0.2)) {
      editing = ModelProvider(
        id: id, name: preset.name, api: preset.api, baseURL: preset.baseURL, keyEnv: preset.keyEnv,
        defaultModel: preset.defaultModel)
    }
  }

  private func reload() async {
    guard let db = workspace.db else { return }
    do {
      providers = try await Task.detached { try db.providers() }.value
      failure = ""
    } catch { failure = error.localizedDescription }
  }

  private func save(_ p: ModelProvider, key: String?, test: Bool) async throws {
    guard let db = workspace.db else { throw LoomError("资料库不可用。") }
    try await Task.detached { try db.saveProvider(p, key: key) }.value
    editing = nil
    await reload()
    workspace.refreshAgents()
    if test { self.test(p) }
  }

  private func test(_ p: ModelProvider) {
    guard let db = workspace.db else { return }
    busy.insert(p.id)
    feedback[p.id] = "正在发送一个最小请求…"
    Task {
      defer { busy.remove(p.id) }
      do {
        let model = try await Task.detached { try db.testProvider(p.id) }.value
        feedback[p.id] = "可用 · " + model
      } catch { feedback[p.id] = error.localizedDescription }
    }
  }

  private func delete(_ p: ModelProvider) {
    guard let db = workspace.db else { return }
    Task {
      do {
        try await Task.detached { try db.deleteProvider(p.id) }.value
        await reload()
        workspace.refreshAgents()
      } catch { feedback[p.id] = error.localizedDescription }
    }
  }
}

/// Inline form for one provider. A new provider starts from a preset; every field stays editable.
private struct ProviderEditor: View {
  let isNew: Bool
  let taken: Set<String>
  let presets: (ModelProvider.Preset) -> Void
  let save: (ModelProvider, String?, Bool) async throws -> Void
  let close: () -> Void
  @State private var draft: ModelProvider
  @State private var models: String
  @State private var key = ""
  @State private var replaceKey: Bool
  @State private var working = false
  @State private var failure = ""

  init(
    draft: ModelProvider, isNew: Bool, taken: Set<String>,
    presets: @escaping (ModelProvider.Preset) -> Void,
    save: @escaping (ModelProvider, String?, Bool) async throws -> Void,
    close: @escaping () -> Void
  ) {
    self.isNew = isNew
    self.taken = taken
    self.presets = presets
    self.save = save
    self.close = close
    _draft = State(initialValue: draft)
    _models = State(initialValue: draft.models.joined(separator: ", "))
    _replaceKey = State(initialValue: isNew || !draft.hasKey)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Image(systemName: "key.horizontal")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Palette.accent)
          .frame(width: 28, height: 28)
          .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: 7))
        Text(isNew ? "添加模型服务商" : "编辑 " + draft.name).font(Typo.heading)
        Spacer()
        Button(action: close) { Image(systemName: "xmark") }
          .buttonStyle(.icon).disabled(working).accessibilityLabel("关闭")
      }
      if isNew {
        FlowLayout(spacing: 6) {
          ForEach(ModelProvider.presets) { preset in
            Button(preset.name) { presets(preset) }
              .buttonStyle(.loom(preset.baseURL == draft.baseURL ? .primary : .ghost, small: true))
          }
        }
        if let note = ModelProvider.presets.first(where: { $0.baseURL == draft.baseURL })?.note {
          Text(note).font(Typo.caption).foregroundStyle(Palette.text3)
        }
      }
      field("名称") { TextField("DeepSeek", text: $draft.name).textFieldStyle(.loom) }
      field("协议") {
        Picker("协议", selection: $draft.api) {
          ForEach(ModelProvider.API.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        .labelsHidden()
        .pickerStyle(.segmented)
      }
      field("Base URL") {
        VStack(alignment: .leading, spacing: 4) {
          TextField("https://api.example.com/v1", text: $draft.baseURL).textFieldStyle(.loomMono)
          Text(draft.api == .openai ? "OpenAI 协议地址包含 /v1，请求发往 …/chat/completions" : "Anthropic 协议地址不含 /v1，请求发往 …/v1/messages")
            .font(Typo.caption).foregroundStyle(Palette.text3)
        }
      }
      field("默认模型") {
        TextField("例如 deepseek-chat（可留空）", text: Binding(
          get: { draft.defaultModel ?? "" }, set: { draft.defaultModel = $0 }))
          .textFieldStyle(.loomMono)
      }
      field("模型列表") {
        TextField("逗号分隔；留空时向服务商查询", text: $models).textFieldStyle(.loomMono)
      }
      field("上下文窗口") {
        TextField("token 数，留空为 128000；接近时自动压缩", text: Binding(
          get: { draft.contextWindow.map(String.init) ?? "" },
          set: { draft.contextWindow = Int($0.filter(\.isNumber)) }))
          .textFieldStyle(.loomMono)
      }
      field("API Key") {
        if replaceKey {
          SecureField(draft.isLocal ? "本机地址可留空" : "sk-…", text: $key).textFieldStyle(.loomMono)
        } else {
          HStack {
            Text("已保存（不显示）").font(Typo.ui).foregroundStyle(Palette.text2)
            Spacer()
            Button("替换") { replaceKey = true }.buttonStyle(.loom(.ghost, small: true))
          }
        }
      }
      field("或环境变量") {
        TextField("例如 DEEPSEEK_API_KEY；已保存的 Key 优先", text: Binding(
          get: { draft.keyEnv ?? "" }, set: { draft.keyEnv = $0 }))
          .textFieldStyle(.loomMono)
      }
      if !failure.isEmpty { NoticeBanner(text: failure, tint: Palette.danger) }
      HStack {
        if isNew {
          Text("ID · " + draft.id).font(Typo.monoSmall).foregroundStyle(Palette.text3)
        }
        Spacer()
        Button("取消", action: close).buttonStyle(.loom(.ghost, small: true)).disabled(working)
        Button("保存") { submit(test: false) }
          .buttonStyle(.loom(small: true)).disabled(working)
        Button {
          submit(test: true)
        } label: {
          HStack(spacing: 6) {
            if working { ProgressView().controlSize(.small) }
            Text("保存并测试")
          }
        }
        .buttonStyle(.loom(.primary, small: true))
        .disabled(working)
        .accessibilityIdentifier("provider-save")
      }
    }
    .padding(18)
    .card()
    .overlay(
      RoundedRectangle(cornerRadius: Theme.cardCorner).strokeBorder(Palette.accent.opacity(0.35), lineWidth: 1)
    )
    .transition(.move(edge: .top).combined(with: .opacity))
  }

  private func field<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Text(label).font(Typo.ui).foregroundStyle(Palette.text2).frame(width: 76, alignment: .trailing)
      content()
    }
  }

  private func submit(test: Bool) {
    var p = draft
    p.models = models.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
    // New providers send their key (or nothing); existing ones only when replacing.
    let sent: String? = replaceKey ? (trimmed.isEmpty && isNew ? nil : trimmed) : nil
    working = true
    failure = ""
    Task {
      defer { working = false }
      do {
        try await save(p, sent, test)
        key = ""
      } catch { failure = error.localizedDescription }
    }
  }
}
