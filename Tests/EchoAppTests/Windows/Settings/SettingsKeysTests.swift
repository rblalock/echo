import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct SettingsKeysTests {
  private func section(_ keyCode: UInt16, from: SettingsSection, held: Bool = false, recording: Bool = false)
    -> SettingsSection?
  {
    SettingsKeys.section(keyCode: keyCode, hasModifiers: held, recording: recording, from: from)
  }

  @Test("↑ and ↓ turn to the section before or after, staying at either end, and leave other keys to the content")
  func arrows() {
    #expect(section(KeyCode.down, from: .sharing) == .macs)
    #expect(section(KeyCode.up, from: .macs) == .sharing)
    #expect(section(KeyCode.up, from: .sharing) == .sharing)
    #expect(section(KeyCode.down, from: .about) == .about)
    #expect(section(KeyCode.tab, from: .macs) == nil)
  }

  @Test("an arrow with a modifier, or while a shortcut is being recorded, goes on to the content")
  func heldOrRecording() {
    #expect(section(KeyCode.down, from: .sharing, held: true) == nil)
    #expect(section(KeyCode.down, from: .sharing, recording: true) == nil)
  }
}
