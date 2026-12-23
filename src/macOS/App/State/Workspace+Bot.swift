import AppKit
import LoomCore
import SwiftUI

/// The resident Loom Bot: its conversation opens from the sidebar or the menu bar, and stays out
/// of the ordinary conversation list.

extension Workspace {
  func refreshBots() {
    guard botSupported, let db else {
      if !bots.isEmpty { bots = [] }
      return
    }
    Task {
      let found = (try? await Task.detached { try db.bots() }.value) ?? bots
      if found != bots {
        bots = found
        // The bot's workspace may have been picked before the bots were known.
        if let project, !userProjects.contains(where: { $0.id == project }) { self.project = defaultProject }
      }
    }
  }

  /// The bot that talks in this conversation, if any.
  func bot(for conversation: String?) -> Bot? {
    guard let conversation else { return nil }
    return bots.first { $0.conversation == conversation }
  }

  var botConversationIDs: Set<String> { Set(bots.compactMap(\.conversation)) }

  /// Projects that are bot workspaces; hidden from project pickers and sidebar groups.
  var botProjectPaths: Set<String> { Set(bots.map { URL(fileURLWithPath: $0.workspace).standardizedFileURL.resolvingSymlinksInPath().path }) }

  /// Open (creating if needed) the bot's conversation in the main window.
  func openBot(_ id: String = Bot.defaultID, then: (() -> Void)? = nil) {
    guard botSupported, let db else {
      error = "后台服务版本过旧，不支持 Loom Bot。请在设置中重启后台服务。"
      return
    }
    Task {
      do {
        let bot = try await Task.detached { try db.openBot(id) }.value
        if let i = bots.firstIndex(where: { $0.id == bot.id }) { bots[i] = bot } else { bots.append(bot) }
        syncBotAccess(bot)
        if kind != .chat { change(.chat) }
        reload()
        select(bot.conversation)
        then?()
      } catch { self.error = error.localizedDescription }
    }
  }

  /// Quick ask from the menu bar: open the bot and send the text as its next message.
  func askBot(_ text: String) {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
    openBot { [weak self] in
      guard let self else { return }
      // The conversation list may still be loading; send once the item is known.
      Task {
        for _ in 0..<40 where self.item == nil { try? await Task.sleep(nanoseconds: 50_000_000) }
        if self.turns.last?.status == "running" {
          self.draft = trimmed
          self.enqueue()
        } else {
          self.draft = trimmed
          self.send()
        }
      }
    }
  }

  /// Save the bot; an engine change moves it to a new conversation, which is opened.
  func saveBot(_ bot: Bot) {
    guard let db else { return }
    Task {
      do {
        let saved = try await Task.detached { try db.saveBot(bot) }.value
        if let i = bots.firstIndex(where: { $0.id == saved.id }) { bots[i] = saved }
        syncBotAccess(saved)
        if saved.conversation == nil { openBot(saved.id) }
      } catch { self.error = error.localizedDescription }
    }
  }
}
