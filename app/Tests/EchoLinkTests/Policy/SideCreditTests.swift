import EchoLink
import EchoWire
import Foundation
import Testing

struct SideCreditTests {
  private static func piece(_ bytes: Int) throws -> FileMessage {
    .data(try #require(FileData(Data(count: bytes))))
  }

  @Test("a sender never has more than 256 KiB of entries and data unread, and a receiver catches one that does")
  func window() throws {
    let cost = SideCredit.cost(of: try Self.piece(FileData.longest))
    var sender = SideCredit()
    var receiver = SideCredit()
    var sent = 0
    var kept = true
    while sender.allows(cost) {
      kept = sender.add(cost) && receiver.add(cost) && kept
      sent += cost
    }
    #expect(kept)
    #expect(sent <= FileCredit.window)
    #expect(sent + cost > FileCredit.window)
    let past = receiver.add(cost)
    #expect(!past)
  }

  @Test("credit comes back once 64 KiB is written, and the largest piece always fits beside what is held back")
  func topUp() throws {
    let cost = SideCredit.cost(of: try Self.piece(FileData.longest))
    var sender = SideCredit()
    var receiver = SideCredit()
    var flowed = true
    for _ in 0..<1_000 {
      flowed = sender.allows(cost) && sender.add(cost) && receiver.add(cost) && flowed
      if let credit = receiver.wrote(cost) {
        flowed = sender.given(credit) && flowed
      }
    }
    #expect(flowed)
    let early = receiver.wrote(SideCredit.topUp - 1)
    #expect(early == nil)
  }

  @Test("an entry and a piece cost exactly their bytes on the wire, header included")
  func costIsWire() throws {
    let path = try #require(WirePath(["project", "notes.txt"]))
    let entry = FileMessage.entry(try #require(FileEntry(path: path, changed: 0, item: .folder)))
    for message in [entry, try Self.piece(1), try Self.piece(FileData.longest)] {
      #expect(SideCredit.cost(of: message) == message.encoded().count)
    }
  }

  @Test("credit back for more than was sent is refused, and the few small messages cost nothing")
  func overGiven() throws {
    var sender = SideCredit()
    let given = sender.given(try #require(FileCredit(bytes: 1)))
    #expect(!given)
    #expect(SideCredit.cost(of: .done) == 0)
    #expect(SideCredit.cost(of: .failed(.cancelled)) == 0)
  }

  @Test("a block costs its 14 bytes and each slice its own, and what a block holds costs nothing")
  func blockCost() throws {
    let block = FileMessage.block(try #require(FileBlock(method: .lzma, unpacked: FileBlock.longest, packed: 70_000)))
    let slice = FileMessage.packed(try #require(FilePacked(Data(count: FileData.longest))))
    #expect(SideCredit.cost(of: block) == 14)
    #expect(SideCredit.cost(of: block) == block.encoded().count)
    #expect(SideCredit.cost(of: slice) == slice.encoded().count)
  }
}
