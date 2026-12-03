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
}
