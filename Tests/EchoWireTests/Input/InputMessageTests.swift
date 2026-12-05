import EchoWire
import Foundation
import Testing

// A timed input message's body: its fields, then its send time.
private func timed(_ fields: [UInt8]) -> Data {
  Data(fields + [UInt8](repeating: 0, count: 8))
}

struct InputMessageTests {
  @Test(
    "a modifier, button, click count, scroll phase or momentum this version doesn't define is refused",
    arguments: [
      (UInt8(2), timed([0x31, 0, 1, 64])),
      (UInt8(3), timed([0, 0, 0, 0, 8])),
      (UInt8(4), timed([32, 1, 1, 0, 0, 0, 0])),
      (UInt8(4), timed([0, 1, 0, 0, 0, 0, 0])),
      (UInt8(5), timed([0, 0, 0, 0, 0, 0, 0, 0, 0, 6, 0])),
      (UInt8(5), timed([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 4])),
    ]
  )
  func undefinedValue(kind: UInt8, body: Data) {
    #expect(throws: WireError.unknownValue) {
      try InputMessage.decode(kind: kind, body: body)
    }
  }

  @Test("modifiers, buttons or click counts this version doesn't define can't be sent")
  func undefinedOut() {
    #expect(Key(code: 0, down: true, modifiers: Modifiers(rawValue: 64)) == nil)
    #expect(Pointer(x: 0, y: 0, buttons: PointerButtons(rawValue: 8)) == nil)
    #expect(Click(button: 32, down: true, count: 1, x: 0, y: 0) == nil)
    #expect(Click(button: 0, down: true, count: 0, x: 0, y: 0) == nil)
  }

  @Test("a scroll's signed deltas read back with their signs")
  func signed() throws {
    let scroll = Scroll(dx: -1, dy: Int32.min, lines: true, phase: .none, momentum: .none)
    let bytes = InputMessage.scroll(scroll)
      .encoded()
    #expect(try InputMessage.decode(kind: bytes[4], body: bytes.dropFirst(5)) == .scroll(scroll))
  }

  @Test("keys, moves, clicks and scrolls carry the time they were stamped with; other messages carry none")
  func stamped() throws {
    let key = InputMessage.key(try #require(Key(code: 0x31, down: true, modifiers: [])))
    let scroll = InputMessage.scroll(Scroll(dx: 0, dy: 1, lines: true, phase: .none, momentum: .none))
    let letGo = InputMessage.letGo(LetGo())
    #expect(key.stamped(42).sent == 42)
    #expect(scroll.stamped(42).sent == 42)
    #expect(letGo.stamped(42) == letGo)
    #expect(letGo.sent == nil)
  }

  @Test("only a key or a button going up, or a scroll or its coasting ending, lets go of something")
  func releases() throws {
    #expect(InputMessage.key(try #require(Key(code: 0x31, down: false, modifiers: []))).releases)
    #expect(InputMessage.click(try #require(Click(button: 0, down: false, count: 1, x: 0, y: 0))).releases)
    #expect(InputMessage.scroll(Scroll(dx: 0, dy: 0, lines: false, phase: .ended, momentum: .none)).releases)
    #expect(InputMessage.scroll(Scroll(dx: 0, dy: 0, lines: false, phase: .cancelled, momentum: .none)).releases)
    #expect(InputMessage.scroll(Scroll(dx: 0, dy: 0, lines: false, phase: .none, momentum: .ended)).releases)
    #expect(!InputMessage.scroll(Scroll(dx: 0, dy: 1, lines: false, phase: .changed, momentum: .none)).releases)
    #expect(!InputMessage.key(try #require(Key(code: 0x31, down: true, modifiers: []))).releases)
    #expect(!InputMessage.pointer(try #require(Pointer(x: 0, y: 0, buttons: .left))).releases)
  }
}
