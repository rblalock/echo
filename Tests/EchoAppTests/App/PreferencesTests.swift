import Foundation
import Testing

@testable import EchoApp

@MainActor
struct PreferencesTests {
  @Test("choices are kept, and the first launch starts with control and system shortcuts on and stats off")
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
    first.showStats = true
    first.pairAgain = true
    first.noteAsked(.accessibility)
    let again = Preferences(defaults)
    #expect(again.showStats)
    #expect(again.pairAgain)
    #expect(again.asked == [.accessibility])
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
}
