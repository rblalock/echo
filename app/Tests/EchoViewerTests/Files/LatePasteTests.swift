import EchoLink
import EchoWire
import Testing

@testable import EchoViewer

struct LatePasteTests {
  private static let onClipboard = FileEnd.landed(FileLanding(outcome: .onClipboard, name: "Picture.png"))

  private static func paste() throws -> Key {
    try #require(Key(code: 9, down: true, modifiers: .command))
  }

  @Test("a ⌘V pressed while a late paste goes waits, and goes once when it lands")
  func lands() throws {
    var late = LatePaste()
    late.wentLate()
    #expect(late.press(try Self.paste()))
    #expect(late.ended(Self.onClipboard) == (try Self.paste()))
    #expect(late.ended(Self.onClipboard) == nil)
  }

  @Test("a ⌘V with no late paste on its way goes at once")
  func nothingGoing() throws {
    var late = LatePaste()
    #expect(!late.press(try Self.paste()))
  }

  @Test("a ⌘V waiting for a late paste that doesn't land there never goes")
  func fails() throws {
    let saved = FileEnd.landed(FileLanding(outcome: .saved, name: "a"))
    for end in [FileEnd.failed(.cancelled), .refused(.noRoom), .dropped, saved] {
      var late = LatePaste()
      late.wentLate()
      late.press(try Self.paste())
      #expect(late.ended(end) == nil)
    }
  }

  @Test("a let go or a newer copy drops the ⌘V waiting, and the paste landing later sends nothing")
  func dropped() throws {
    var late = LatePaste()
    late.wentLate()
    late.press(try Self.paste())
    late.drop()
    #expect(late.ended(Self.onClipboard) == nil)
  }

  @Test("several ⌘V pressed while a late paste goes make one")
  func severalPresses() throws {
    var late = LatePaste()
    late.wentLate()
    let first = try Self.paste()
    let last = try #require(Key(code: 9, down: true, modifiers: [.command, .capsLock]))
    late.press(first)
    late.press(last)
    #expect(late.ended(Self.onClipboard) == last)
  }

  @Test("with two late pastes on their way, the ⌘V waits for the second, the one of what is copied now")
  func twoGoing() throws {
    var late = LatePaste()
    late.wentLate()
    late.wentLate()
    late.press(try Self.paste())
    #expect(late.ended(Self.onClipboard) == nil)
    #expect(late.ended(Self.onClipboard) == (try Self.paste()))
  }

  @Test("an end heard before its paste is told it went late leaves nothing on its way")
  func endBeforeLate() throws {
    var late = LatePaste()
    #expect(late.ended(Self.onClipboard) == nil)
    late.wentLate()
    #expect(!late.press(try Self.paste()))
  }
}
