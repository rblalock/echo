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

  @Test(
    "files offered have a number, copied files or a picture, never a drag, 1 to 100,000 items, and one item for a picture"
  )
  func filesOffered() throws {
    let most = FileOffer.mostItems
    #expect(FilesOffered(id: 1, purpose: .pastedFiles, items: most, bytes: 0, name: "a") != nil)
    #expect(FilesOffered(id: 1, purpose: .pastedPicture, items: 1, bytes: 0, name: "a") != nil)
    #expect(FilesOffered(id: 0, purpose: .pastedFiles, items: 1, bytes: 0, name: "a") == nil)
    #expect(FilesOffered(id: 1, purpose: .dropped, items: 1, bytes: 0, name: "a") == nil)
    #expect(FilesOffered(id: 1, purpose: .dragged, items: 1, bytes: 0, name: "a") == nil)
    #expect(FilesOffered(id: 1, purpose: .pastedFiles, items: 0, bytes: 0, name: "a") == nil)
    #expect(FilesOffered(id: 1, purpose: .pastedFiles, items: most + 1, bytes: 0, name: "a") == nil)
    #expect(FilesOffered(id: 1, purpose: .pastedPicture, items: 2, bytes: 0, name: "a") == nil)
    // The same, read: id 0, then a dropped purpose, then a drag, then a picture of two items.
    let offered = try #require(FilesOffered(id: 1, purpose: .pastedFiles, items: 2, bytes: 0, name: "a"))
    let body = ControlMessage.filesOffered(offered)
      .encoded()
      .dropFirst(Framing.headerSize)
    let changes = [
      (0, UInt8(0)), (4, FilePurpose.dropped.rawValue), (4, FilePurpose.dragged.rawValue),
      (4, FilePurpose.pastedPicture.rawValue),
    ]
    for (at, value) in changes {
      var changed = Data(body)
      changed[at] = value
      #expect(throws: WireError.unknownValue) {
        try ControlMessage.decode(kind: 18, body: changed)
      }
    }
  }

  @Test("only the shared Mac may offer files or a drag")
  func filesOfferedSender() throws {
    let offered = try #require(FilesOffered(id: 1, purpose: .pastedFiles, items: 1, bytes: 0, name: "a"))
    #expect(ControlMessage.filesOffered(offered).sender == .sharedMac)
    let item = try #require(DragItem(.file, named: "a"))
    let dragged = try #require(DragOffered(id: 1, items: [item]))
    #expect(ControlMessage.dragOffered(dragged).sender == .sharedMac)
  }

  @Test("a drag offered has a number and 1 to 64 files or folders, each named as one part of a path, made or read")
  func dragOffered() throws {
    let file = try #require(DragItem(.file, named: "a"))
    for name in ["", ".", "..", "a/b"] {
      #expect(DragItem(.folder, named: name) == nil)
    }
    #expect(DragOffered(id: 1, items: Array(repeating: file, count: DragOffered.mostItems)) != nil)
    #expect(DragOffered(id: 0, items: [file]) == nil)
    #expect(DragOffered(id: 1, items: []) == nil)
    #expect(DragOffered(id: 1, items: Array(repeating: file, count: DragOffered.mostItems + 1)) == nil)
    // The same, read: id 0, then no items, then 65, then an item that is neither a file nor a folder, then one named
    // "..", then one named "a/".
    let named = try #require(DragItem(.file, named: "a."))
    let offered = try #require(DragOffered(id: 1, items: [named]))
    let body = ControlMessage.dragOffered(offered)
      .encoded()
      .dropFirst(Framing.headerSize)
    let changes = [
      (0, UInt8(0)), (4, UInt8(0)), (4, UInt8(DragOffered.mostItems + 1)), (5, UInt8(3)), (7, UInt8(ascii: ".")),
      (8, UInt8(ascii: "/")),
    ]
    for (at, value) in changes {
      var changed = Data(body)
      changed[at] = value
      #expect(throws: WireError.unknownValue) {
        try ControlMessage.decode(kind: 19, body: changed)
      }
    }
  }

  @Test("a notice that files copied there couldn't be read is value 10")
  func filesUnreadable() {
    let bytes = Data([1, 0, 0, 0, 11, 10])
    let notice = ControlMessage.notice(.filesUnreadable)
    #expect(notice.encoded() == bytes)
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
