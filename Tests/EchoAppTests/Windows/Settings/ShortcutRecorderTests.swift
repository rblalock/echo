import EchoWire
import Testing

@testable import EchoApp

struct ShortcutRecorderTests {
  private func outcome(_ code: UInt16, _ character: String?, _ modifiers: Modifiers) -> ShortcutRecorder.Outcome {
    ShortcutRecorder.outcome(keyCode: code, character: character, modifiers: modifiers, macOSKeeps: [])
  }

  @Test("Esc alone stops; a key that types nothing is noted; a refused shortcut says why; one that can is kept")
  func outcomes() {
    #expect(outcome(KeyCode.escape, KeyCharacters.escape, []) == .stop)
    #expect(outcome(KeyCode.escape, KeyCharacters.escape, .command) == .kept(.standard))
    #expect(outcome(KeyCode.c, "", [.control, .option]) == .typesNothing)
    #expect(outcome(KeyCode.c, nil, [.control, .option]) == .typesNothing)
    let tab = ControlShortcut(keyCode: KeyCode.tab, character: "\t", modifiers: .command)
    #expect(outcome(KeyCode.tab, "\t", .command) == .refused(tab, .macOSKeeps))
    let chosen = ControlShortcut(keyCode: KeyCode.c, character: "c", modifiers: [.control, .option])
    #expect(outcome(KeyCode.c, "c", [.control, .option]) == .kept(chosen))
  }
}
