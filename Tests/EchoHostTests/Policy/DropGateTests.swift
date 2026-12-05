import EchoLink
import EchoWire
import Testing

@testable import EchoHost

struct DropGateTests {
  private static func offer(bytes: UInt64, purpose: FilePurpose = .dropped) throws -> FileOffer {
    try #require(FileOffer(purpose: purpose, items: 1, bytes: bytes, name: "a"))
  }

  @Test("an offer is refused when the room is under its bytes and a gigabyte")
  func room() throws {
    let gigabyte = Int64(DropGate.spare)
    #expect(DropGate.refusal(for: try Self.offer(bytes: 10), mayDrop: true, locked: false, room: gigabyte + 11) == nil)
    #expect(
      DropGate.refusal(for: try Self.offer(bytes: 10), mayDrop: true, locked: false, room: gigabyte + 10) == .noRoom
    )
    #expect(DropGate.refusal(for: try Self.offer(bytes: 0), mayDrop: true, locked: false, room: gigabyte) == .noRoom)
  }

  @Test("room is weighed without overflowing, whatever the numbers")
  func overflow() {
    #expect(!DropGate.fits(.max, in: .max))
    #expect(DropGate.fits(UInt64(Int64.max) - DropGate.spare - 1, in: .max))
    #expect(!DropGate.fits(0, in: -1))
    #expect(!DropGate.fits(0, in: 0))
  }

  @Test("an offer is refused while the screen is locked, or from a Mac that can't control, dropped or pasted")
  func who() throws {
    let room = Int64.max
    #expect(DropGate.refusal(for: try Self.offer(bytes: 1), mayDrop: true, locked: true, room: room) == .locked)
    #expect(DropGate.refusal(for: try Self.offer(bytes: 1), mayDrop: false, locked: false, room: room) == .notAllowed)
    let pasted = try Self.offer(bytes: 1, purpose: .pastedFiles)
    #expect(DropGate.refusal(for: pasted, mayDrop: true, locked: false, room: room) == nil)
    #expect(DropGate.refusal(for: pasted, mayDrop: false, locked: false, room: room) == .notAllowed)
    let picture = try Self.offer(bytes: 1, purpose: .pastedPicture)
    #expect(DropGate.refusal(for: picture, mayDrop: false, locked: false, room: room) == .notAllowed)
    #expect(DropGate.refusal(for: try Self.offer(bytes: 1), mayDrop: true, locked: false, room: nil) == .cantUseFolder)
  }

  @Test("a pasted picture is at most 64 MiB, whatever the room on the disk")
  func picture() throws {
    let longest = try Self.offer(bytes: HeldPicture.longest, purpose: .pastedPicture)
    #expect(DropGate.refusal(for: longest, mayDrop: true, locked: false, room: nil) == nil)
    let over = try Self.offer(bytes: HeldPicture.longest + 1, purpose: .pastedPicture)
    #expect(DropGate.refusal(for: over, mayDrop: true, locked: false, room: .max) == .noRoom)
  }
}
