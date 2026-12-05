import EchoLink
import EchoWire
import Testing

@testable import EchoViewer

struct BringRuleTests {
  private static func offered(_ bytes: UInt64, picture: Bool = false) throws -> FilesOffered {
    try #require(
      FilesOffered(id: 1, purpose: picture ? .pastedPicture : .pastedFiles, items: 1, bytes: bytes, name: "a")
    )
  }

  private static func choice(_ offered: FilesOffered, writes: Bool = true, since: Duration? = .seconds(1))
    -> BringRule.Choice
  {
    BringRule.choice(for: offered, writes: writes, sinceLetGo: since, taken: false)
  }

  @Test("an offer up to 32 MiB is brought, and one a byte over waits to be asked")
  func limit() throws {
    #expect(Self.choice(try Self.offered(32 << 20)) == .bring)
    #expect(Self.choice(try Self.offered((32 << 20) + 1)) == .ask)
    #expect(BringRule.most == 33_554_432)
  }

  @Test("an offer in a visit where control was never taken is left")
  func neverControlled() throws {
    #expect(Self.choice(try Self.offered(1), writes: false) == .leave)
  }

  @Test("an offer with no let go before it, a second after one let go, or one more than 15 s after it, is left")
  func afterLetGo() throws {
    let offered = try Self.offered(1)
    #expect(Self.choice(offered, since: nil) == .leave)
    #expect(BringRule.choice(for: offered, writes: true, sinceLetGo: .seconds(1), taken: true) == .leave)
    #expect(Self.choice(offered, since: .seconds(15)) == .bring)
    #expect(Self.choice(offered, since: .milliseconds(15_001)) == .leave)
  }

  @Test("a picture over 64 MiB is never brought, and one of 64 MiB waits to be asked")
  func picture() throws {
    #expect(Self.choice(try Self.offered(HeldPicture.longest + 1, picture: true)) == .tooBig)
    #expect(Self.choice(try Self.offered(HeldPicture.longest, picture: true)) == .ask)
  }
}
