import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct MainKeysTests {
  @Test("Esc puts the sidebar away, and only Esc alone while it shows over the card")
  func escape() {
    let escape = KeyCode.escape
    #expect(
      MainKeys.event(keyCode: escape, hasModifiers: false, prompting: false, overlayShown: true)
        == .dismissSidebarOverlay
    )
    #expect(MainKeys.event(keyCode: escape, hasModifiers: true, prompting: false, overlayShown: true) == nil)
    #expect(MainKeys.event(keyCode: escape, hasModifiers: false, prompting: false, overlayShown: false) == nil)
  }

  @Test("Esc answers Stay while the switch prompt asks")
  func stay() {
    #expect(MainKeys.event(keyCode: KeyCode.escape, hasModifiers: false, prompting: true, overlayShown: true) == .stay)
  }
}
