import LoomCore
import SwiftUI

/// Header controls of a bot conversation: memory files, scheduled tasks and bot settings, each in
/// a panel attached to its button.
struct BotHeaderActions: View {
  @ObservedObject var workspace: Workspace
  let bot: Bot
  @State private var memory = false
  @State private var tasks = false
  @State private var settings = false

  var body: some View {
    HStack(spacing: 6) {
      Button { memory = true } label: { Label("记忆", systemImage: "brain") }
        .buttonStyle(.loom(.ghost, small: true))
        .popover(isPresented: $memory, arrowEdge: .bottom) { BotMemoryPanel(workspace: workspace, bot: bot).popoverSurface() }
        .accessibilityIdentifier("bot-memory")
      Button { tasks = true } label: { Label("定时任务", systemImage: "clock") }
        .buttonStyle(.loom(.ghost, small: true))
        .popover(isPresented: $tasks, arrowEdge: .bottom) { BotTasksPanel(workspace: workspace, bot: bot).popoverSurface() }
        .accessibilityIdentifier("bot-tasks")
      Button { settings = true } label: { Image(systemName: "slider.horizontal.3") }
        .buttonStyle(.icon)
        .help("Bot 设置").accessibilityLabel("Bot 设置")
        .popover(isPresented: $settings, arrowEdge: .bottom) {
          BotSettingsPanel(workspace: workspace, bot: bot) { settings = false }.popoverSurface()
        }
        .accessibilityIdentifier("bot-settings")
    }
  }
}

/// Edit SOUL.md, USER.md and MEMORY.md. The bot also updates USER.md and MEMORY.md itself.
struct BotMemoryPanel: View {
  @ObservedObject var workspace: Workspace
  let bot: Bot
  /// Fixed width in a popover; nil fills the Settings column.
  var width: CGFloat? = 460
  @State private var file = Bot.File.memory
  @State private var text = ""
  @State private var loaded = ""
  @State private var note = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Picker("文件", selection: $file) {
        ForEach(Bot.File.allCases, id: \.self) { Text($0.title).tag($0) }
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      Text(caption).font(Typo.caption).foregroundStyle(Palette.text3)
        .fixedSize(horizontal: false, vertical: true)
      TextEditor(text: $text)
        .font(Typo.mono)
        .scrollContentBackground(.hidden)
        .padding(6)
        .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
        .frame(height: 260)
      HStack {
        Text(note).font(Typo.caption).foregroundStyle(Palette.text2)
        Spacer()
        Button("还原") { text = loaded }.buttonStyle(.loom(.ghost, small: true)).disabled(text == loaded)
        Button("保存") { save() }.buttonStyle(.loom(.primary, small: true)).disabled(text == loaded)
          .accessibilityIdentifier("bot-memory-save")
      }
    }
    .padding(14)
    .frame(width: width)
    .task(id: file) { await load() }
  }

  private var caption: String {
    switch file {
    case .soul: "\(bot.name) 的人格与语气。每轮开始前会合成进 AGENTS.md / CLAUDE.md。"
    case .user: "关于你的事实与偏好。你告诉 \(bot.name) 的事，它会自己记在这里。"
    case .memory: "\(bot.name) 的长期笔记：决定、事实、待跟进的事。它会自己维护，你也可以直接改。"
    }
  }

  private func load() async {
    guard let db = workspace.db else { return }
    let f = file
    do {
      let value = try await Task.detached { try db.botFile(bot.id, f) }.value
      text = value
      loaded = value
      note = ""
    } catch { note = error.localizedDescription }
  }

  private func save() {
    guard let db = workspace.db else { return }
    let f = file, value = text
    Task {
      do {
        try await Task.detached { try db.saveBotFile(bot.id, f, text: value) }.value
        loaded = value
        note = "已保存，下一轮生效"
      } catch { note = error.localizedDescription }
    }
  }
}

/// Scheduled tasks: list, add, run now, enable or delete.
struct BotTasksPanel: View {
  @ObservedObject var workspace: Workspace
  let bot: Bot
  var width: CGFloat? = 420
  @State private var tasks = [BotTask]()
  @State private var title = ""
  @State private var prompt = ""
  @State private var kind = "daily"
  @State private var time = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: .now) ?? .now
  @State private var interval = "1h"
  @State private var removing: BotTask?
  @State private var note = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if width != nil { Text("定时任务").font(Typo.uiMedium) }
      if tasks.isEmpty {
        Text("还没有任务。到点时 \(bot.name) 会在这个对话里执行，并按通知设置提醒你。")
          .font(Typo.caption).foregroundStyle(Palette.text3)
          .fixedSize(horizontal: false, vertical: true)
      }
      ForEach(tasks) { t in
        HStack(alignment: .top, spacing: 8) {
          Toggle("", isOn: Binding(get: { t.enabled }, set: { toggle(t, $0) }))
            .toggleStyle(.switch).controlSize(.mini).labelsHidden()
          VStack(alignment: .leading, spacing: 2) {
            Text(t.title).font(Typo.uiMedium).lineLimit(1)
            Text(detail(t)).font(Typo.caption).foregroundStyle(Palette.text3).lineLimit(2)
          }
          Spacer(minLength: 4)
          Button("运行") { run(t) }.buttonStyle(.loom(.ghost, small: true))
          Button { removing = t } label: { Image(systemName: "trash") }.buttonStyle(.icon)
            .help("删除任务").accessibilityLabel("删除任务")
        }
        .padding(8)
        .background(Palette.sunken, in: RoundedRectangle(cornerRadius: Theme.corner))
      }
      Rectangle().fill(Palette.line).frame(height: 1)
      TextField("标题，例如「早间简报」", text: $title).textFieldStyle(.loom)
      TextField("要 \(bot.name) 做什么", text: $prompt, axis: .vertical)
        .textFieldStyle(.loom)
        .lineLimit(2...5)
      HStack(spacing: 8) {
        Picker("计划", selection: $kind) {
          Text("每天").tag("daily")
          Text("工作日").tag("weekdays")
          Text("每隔").tag("every")
        }
        .labelsHidden()
        .frame(width: 90)
        if kind == "every" {
          Picker("间隔", selection: $interval) {
            Text("15 分钟").tag("15m")
            Text("30 分钟").tag("30m")
            Text("1 小时").tag("1h")
            Text("2 小时").tag("2h")
            Text("4 小时").tag("4h")
            Text("12 小时").tag("12h")
          }
          .labelsHidden()
          .frame(width: 100)
        } else {
          DatePicker("时间", selection: $time, displayedComponents: .hourAndMinute)
            .labelsHidden()
            .environment(\.locale, Locale(identifier: "zh-Hans_CN"))
        }
        Spacer()
        Button("添加") { add() }
          .buttonStyle(.loom(.primary, small: true))
          .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || prompt.trimmingCharacters(in: .whitespaces).isEmpty)
          .accessibilityIdentifier("bot-task-add")
      }
      if !note.isEmpty { Text(note).font(Typo.caption).foregroundStyle(Palette.text2) }
      Text("无人值守时用 \(bot.name) 的权限档（\(bot.access.title)）。「问我」档遇到写操作会等你在 Loom 里批准。")
        .font(Typo.caption).foregroundStyle(Palette.text3)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(14)
    .frame(width: width)
    .task { await load() }
    .confirmationDialog(
      "删除任务「\(removing?.title ?? "")」？",
      isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
      presenting: removing
    ) { task in
      Button("删除", role: .destructive) { remove(task) }
      Button("取消", role: .cancel) {}
    } message: { _ in Text("之后不会再按时执行。已有的对话内容保留。") }
  }

  /// loomd records "started", "queued", or "failed: reason" and "skipped: reason".
  private static func status(_ text: String) -> String {
    let parts = text.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
    let names = ["started": "已启动", "queued": "已排队", "failed": "失败", "skipped": "已跳过"]
    guard let key = parts.first, let name = names[key] else { return text }
    return parts.count > 1 ? name + "（\(parts[1])）" : name
  }
  /// "daily 09:00" → 每天 09:00; anything else stays as written.
  private static func schedule(_ text: String) -> String {
    let parts = text.split(separator: " ", maxSplits: 1).map(String.init)
    let names = ["daily": "每天", "weekdays": "工作日", "every": "每隔"]
    guard parts.count == 2, let name = names[parts[0]] else { return text }
    let time = parts[0] == "every"
      ? parts[1].replacingOccurrences(of: "m", with: " 分钟").replacingOccurrences(of: "h", with: " 小时")
      : parts[1]
    return name + " " + time
  }

  private func detail(_ t: BotTask) -> String {
    let format = DateFormatter()
    format.dateFormat = "M月d日 HH:mm"
    let next = t.next.map { "下次 " + format.string(from: Date(timeIntervalSince1970: $0)) } ?? "已停用"
    let last = t.lastStatus.map { " · 上次" + Self.status($0) } ?? ""
    return Self.schedule(t.schedule) + " · " + next + last
  }

  private func load() async {
    guard let db = workspace.db else { return }
    tasks = (try? await Task.detached { try db.botTasks(bot.id) }.value) ?? []
  }

  private func perform(
    _ work: @escaping @Sendable (DaemonClient) throws -> Void, done: String = "",
    then: @escaping () -> Void = {}
  ) {
    guard let db = workspace.db else { return }
    Task {
      do {
        try await Task.detached { try work(db) }.value
        note = done
        then()
        await load()
      } catch { note = error.localizedDescription }
    }
  }

  private func add() {
    let clock = Calendar.current.dateComponents([.hour, .minute], from: time)
    let when = kind == "every" ? interval : String(format: "%02d:%02d", clock.hour ?? 9, clock.minute ?? 0)
    let task = BotTask(bot: bot.id, title: title, prompt: prompt, schedule: kind + " " + when)
    // The text stays when the task could not be saved.
    perform({ try $0.saveBotTask(task) }, done: "已添加") {
      title = ""
      prompt = ""
    }
  }
  private func toggle(_ t: BotTask, _ on: Bool) {
    var changed = t
    changed.enabled = on
    perform { try $0.saveBotTask(changed) }
  }
  private func run(_ t: BotTask) {
    let id = t.id
    perform({ _ = try $0.runBotTask(id) }, done: "已开始，结果会出现在对话里")
    workspace.reload()
  }
  private func remove(_ t: BotTask) {
    let id = t.id
    perform { try $0.deleteBotTask(id) }
  }
}

/// Name, engine (installed agent or Loom Agent provider) and access level.
struct BotSettingsPanel: View {
  @ObservedObject var workspace: Workspace
  let bot: Bot
  /// Shown in the Settings page rather than a popover: no title or cancel button.
  var inline = false
  let close: () -> Void
  @State private var name = ""
  @State private var engine = ""
  @State private var access = AccessMode.ask

  /// Engine choices as `agent` or `loom|provider/model`.
  private var engines: [(id: String, title: String)] {
    var list = [(id: String, title: String)]()
    for p in workspace.providers {
      if let model = workspace.firstModel(of: p) {
        list.append(("loom|" + ProviderModel(provider: p.id, model: model).value, "Loom Agent · \(p.name) · \(model)"))
      }
    }
    for s in workspace.composers where s.agent != .loom && !s.agent.isCustomACP {
      list.append((s.agent.rawValue, s.agent.name))
    }
    // What the bot uses now is always a choice, also when it is not set up yet.
    if !list.contains(where: { $0.id == current }) {
      let title =
        bot.agent != .loom
        ? bot.agent.name + "（现在不能使用）"
        : "Loom Agent · " + (bot.model ?? (workspace.providers.isEmpty ? "还没有模型服务商" : "默认模型"))
      list.insert((current, title), at: 0)
    }
    return list
  }
  private var current: String {
    bot.agent == .loom ? "loom|" + (bot.model ?? "") : bot.agent.rawValue
  }
  private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var changed: Bool { trimmedName != bot.name || engine != current || access != bot.access }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if !inline { Text("Bot 设置").font(Typo.uiMedium) }
      TextField("名称", text: $name).textFieldStyle(.loom)
      Picker("引擎", selection: $engine) {
        ForEach(engines, id: \.id) { Text($0.title).tag($0.id) }
      }
      if agent == .loom && workspace.providers.isEmpty {
        Button("添加模型服务商") {
          close()
          workspace.openSettings(.providers)
        }.buttonStyle(.loom(small: true))
      }
      Picker("权限", selection: $access) {
        Text("问我").tag(AccessMode.ask)
        if agent.supports(.auto) { Text("自动审核").tag(AccessMode.auto) }
        Text("全部授权").tag(AccessMode.full)
      }
      .pickerStyle(.segmented)
      if access == .full {
        Label(
          "全部授权会持久保存：后台定时任务与后续对话将自动批准所有文件修改与终端命令，无需人工确认。",
          systemImage: "exclamationmark.triangle.fill"
        )
        .font(Typo.caption).foregroundStyle(Palette.warning)
        .fixedSize(horizontal: false, vertical: true)
      }
      Text("换服务商或模型时沿用当前对话；换引擎会开新对话，记忆文件保留。工作区：\(bot.workspace)")
        .font(Typo.caption).foregroundStyle(Palette.text3)
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
      HStack {
        Spacer()
        if !inline { Button("取消", action: close).buttonStyle(.loom(.ghost, small: true)) }
        Button("保存") { save() }.buttonStyle(.loom(.primary, small: true))
          .disabled(!changed || trimmedName.isEmpty)
          .accessibilityIdentifier("bot-settings-save")
      }
    }
    .padding(14)
    .frame(width: inline ? nil : 400)
    .onAppear {
      name = bot.name
      access = bot.access
      engine = current
    }
  }

  private var agent: Agent { engine.hasPrefix("loom|") ? .loom : Agent(rawValue: engine) ?? .loom }

  private func save() {
    var b = bot
    b.name = trimmedName
    b.agent = agent
    b.model = agent == .loom && engine != "loom|" ? String(engine.dropFirst(5)) : nil
    b.access = agent.supports(access) ? access : .ask
    workspace.saveBot(b)
    close()
  }
}
