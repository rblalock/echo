import EchoLink
import EchoWire
import Testing

@testable import EchoViewer

struct TakeGateTests {
  private static let offered = FilesOffered(id: 3, purpose: .pastedFiles, items: 2, bytes: 100, name: "a")

  @Test("an offer on the stream that differs from what was offered is a bad entry")
  func differs() throws {
    let offered = try #require(Self.offered)
    let room = Int64.max
    let same = try #require(FileOffer(purpose: .pastedFiles, items: 2, bytes: 100, name: "a"))
    #expect(TakeGate.answer(to: same, offered: offered, room: room) == .take)
    let others = [
      FileOffer(purpose: .pastedPicture, items: 1, bytes: 100, name: "a"),
      FileOffer(purpose: .pastedFiles, items: 3, bytes: 100, name: "a"),
      FileOffer(purpose: .pastedFiles, items: 2, bytes: 101, name: "a"),
      FileOffer(purpose: .pastedFiles, items: 2, bytes: 100, name: "b"),
    ]
    for other in others {
      #expect(TakeGate.answer(to: try #require(other), offered: offered, room: room) == .fail(.badEntry))
    }
  }

  @Test("an offer that would leave under a gigabyte free is refused, and a picture asks for no room")
  func room() throws {
    let offered = try #require(Self.offered)
    let offer = try #require(FileOffer(purpose: .pastedFiles, items: 2, bytes: 100, name: "a"))
    let tight = Int64(Room.spare) + 100
    #expect(TakeGate.answer(to: offer, offered: offered, room: tight) == .refuse(.noRoom))
    #expect(TakeGate.answer(to: offer, offered: offered, room: nil) == .refuse(.cantUseFolder))
    let picture = try #require(FilesOffered(id: 4, purpose: .pastedPicture, items: 1, bytes: 9, name: "Picture.png"))
    let shown = try #require(FileOffer(purpose: .pastedPicture, items: 1, bytes: 9, name: "Picture.png"))
    #expect(TakeGate.answer(to: shown, offered: picture, room: nil) == .take)
  }
}
