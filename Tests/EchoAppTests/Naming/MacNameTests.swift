import Testing

@testable import EchoApp

@MainActor
struct MacNameTests {
  @Test("a name typed drops what can't be shown and stops at forty characters")
  func typed() {
    #expect(MacName.typed("Stu\u{202E}dio\n") == "Studio")
    #expect(MacName.typed(String(repeating: "a", count: 50)).count == MacName.longest)
  }

  @Test("a name typed never passes what the wire carries, however its characters are built")
  func typedFitsTheWire() {
    let stacked = String(repeating: "e\u{301}\u{302}\u{303}\u{304}\u{305}\u{306}", count: MacName.longest)
    #expect(MacName.typed(stacked).utf8.count <= 255)
  }

  @Test("a name kept is trimmed, and one with nothing left, or the Mac's own, is no name")
  func chosen() {
    #expect(MacName.chosen("  Studio  ", own: "Kaan's Mac") == "Studio")
    #expect(MacName.chosen("   ", own: "Kaan's Mac") == nil)
    #expect(MacName.chosen("Kaan's Mac ", own: "Kaan's Mac") == nil)
  }
}
