import EchoUI
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct PreferencesTests {
  @Test("choices and names are kept, and a first launch starts with control, shortcuts and update checks on, stats off")
  func preferencesKept() throws {
    // One fixed domain, emptied before and after: macOS keeps an empty file per domain, so a name per run would
    // leave one behind each time.
    let suite = "echo-tests-preferences"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    // Each key it set, then the domain: removing the domain alone leaves a late write on disk.
    defer {
      defaults.persistentDomain(forName: suite)?
        .keys
        .forEach(defaults.removeObject)
      defaults.removePersistentDomain(forName: suite)
    }
    let first = Preferences(defaults)
    #expect(first.newMacsControl)
    #expect(first.systemShortcuts)
    #expect(!first.showStats)
    #expect(!first.pairAgain)
    #expect(!first.listLost)
    #expect(first.checksForUpdates)
    first.checksForUpdates = false
    first.showStats = true
    first.pairAgain = true
    first.listLost = true
    first.noteAsked(.accessibility)
    first.looks.thisMac = MacLook(name: "Desk", icon: .iMac)
    let again = Preferences(defaults)
    #expect(again.looks.thisMac == MacLook(name: "Desk", icon: .iMac))
    #expect(again.showStats)
    #expect(again.pairAgain)
    #expect(again.listLost)
    #expect(again.asked == [.accessibility])
    #expect(!again.checksForUpdates)
  }

  @Test("the guide's mark is kept across launches until cleared")
  func guideMarkKept() throws {
    let suite = "echo-tests-guide-mark"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer {
      defaults.persistentDomain(forName: suite)?
        .keys
        .forEach(defaults.removeObject)
      defaults.removePersistentDomain(forName: suite)
    }
    let mark = GuideMark(
      permission: .screenRecording,
      origin: .setup,
      dropped: true,
      at: Date(timeIntervalSinceReferenceDate: 1000)
    )
    let first = Preferences(defaults)
    #expect(first.guideMark == nil)
    first.guideMark = mark
    #expect(Preferences(defaults).guideMark == mark)
    first.guideMark = nil
    #expect(Preferences(defaults).guideMark == nil)
  }

  @Test("the control shortcut is ⌘Esc at first, kept once chosen, and ⌘Esc again when the one kept is refused")
  func controlShortcutKept() throws {
    let suite = "echo-tests-control-shortcut"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer {
      defaults.persistentDomain(forName: suite)?
        .keys
        .forEach(defaults.removeObject)
      defaults.removePersistentDomain(forName: suite)
    }
    let first = Preferences(defaults)
    #expect(first.controlShortcut == .standard)
    let chosen = ControlShortcut(keyCode: 8, character: "c", modifiers: [.control, .option])
    first.controlShortcut = chosen
    #expect(Preferences(defaults).controlShortcut == chosen)
    first.controlShortcut = ControlShortcut(keyCode: 48, character: "\t", modifiers: .command)
    #expect(Preferences(defaults).controlShortcut == .standard)
  }

  @Test("names and icons kept by another version that no longer read are dropped, and each Mac shows its own")
  func unreadableLooks() throws {
    let suite = "echo-tests-looks"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(Data("[1, 2]".utf8), forKey: "macLooks")
    #expect(Preferences(defaults).looks == MacLooks())
  }
}
