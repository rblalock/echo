import AppKit
import EchoWire
import Testing

@testable import EchoApp

@MainActor
struct MainMenuTests {
  @Test("every key of Echo's menus is one MenuKeys holds, so the control shortcut is refused each one")
  func keysAreMenuKeys() {
    let menu = MainMenu.make(
      settings: {},
      checkUpdates: {},
      viewer: { nil },
      controlShortcut: { .standard },
      control: {},
      stats: {},
      scale: { _ in },
      sidebarShown: { nil },
      toggleSidebar: {},
      showWindow: {}
    )
    let items = menu.items.flatMap { $0.submenu?.items ?? [] }
    let keyed = items.filter { !$0.keyEquivalent.isEmpty && $0.title != MainMenuWords.takeControl }
    let chords = keyed.compactMap { item in
      item.keyEquivalent.first.map { MenuChord($0, Modifiers(item.keyEquivalentModifierMask)) }
    }
    #expect(chords.count == keyed.count)
    #expect(Set(chords) == MenuKeys.chords)
  }
}
