import Carbon.HIToolbox
import EchoWire
import Testing

@testable import EchoApp

struct KeyChordTests {
  @Test(
    "macOS's own shortcuts read as chords: Carbon's bits, Fn dropped on a function key, a shortcut with no key none"
  )
  func carbon() {
    let fill = KeyChord.carbon(code: Int(KeyCode.f), modifiers: controlKey | Int(kEventKeyModifierFnMask))
    #expect(fill == KeyChord(keyCode: KeyCode.f, modifiers: [.function, .control]))
    let voiceOver = KeyChord.carbon(code: Int(KeyCode.f5), modifiers: cmdKey | Int(kEventKeyModifierFnMask))
    #expect(voiceOver == KeyChord(keyCode: KeyCode.f5, modifiers: .command))
    let all = KeyChord.carbon(code: Int(KeyCode.q), modifiers: cmdKey | shiftKey | optionKey)
    #expect(all == KeyChord(keyCode: KeyCode.q, modifiers: [.shift, .option, .command]))
    #expect(KeyChord.carbon(code: Int(UInt16.max), modifiers: cmdKey) == nil)
  }
}
