import EchoWire
import Foundation
import Testing

struct ControlMessageTests {
  @Test("a kind the control lane doesn't carry is refused")
  func unknownKind() {
    #expect(throws: WireError.unknownKind(99)) {
      try ControlMessage.decode(kind: 99, body: Data())
    }
  }

  @Test(
    "a value this version doesn't define is refused",
    arguments: [
      (UInt8(6), Data([2])),
      (UInt8(11), Data([0])),
      (UInt8(7), Data([17])),
    ]
  )
  func undefinedValue(kind: UInt8, body: Data) {
    #expect(throws: WireError.unknownValue) {
      try ControlMessage.decode(kind: kind, body: body)
    }
  }

  @Test("more displays than any Mac drives are cut to the first 16, and more than 16 are refused when read")
  func tooManyDisplays() {
    let display = DisplayInfo(id: 1, name: "", pixelWidth: 1, pixelHeight: 1, pointWidth: 1, pointHeight: 1)
    #expect(Displays(firstOf: Array(repeating: display, count: 17)).list.count == Displays.most)
    #expect(throws: WireError.unknownValue) {
      try ControlMessage.decode(kind: 7, body: Data([17]))
    }
  }

  @Test("clipboard text longer than 256 KiB is refused when read, before its bytes are")
  func clipboardTooLong() {
    let length = UInt32(ClipboardText.longest + 1)
    let shifts = [0, 8, 16, 24]
    let body = Data(shifts.map { UInt8(truncatingIfNeeded: length >> $0) })
    #expect(throws: WireError.tooLong(ClipboardText.longest + 1)) {
      try InputMessage.decode(kind: 32, body: body)
    }
    #expect(ClipboardText(String(repeating: "a", count: ClipboardText.longest + 1)) == nil)
  }
}
