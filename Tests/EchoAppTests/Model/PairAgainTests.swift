import Testing

@testable import EchoApp

@MainActor
struct PairAgainTests {
  @Test("a Mac whose key was made anew says to pair again only when it lost a list of Macs paired with the old one")
  func starts() {
    #expect(PairAgain.starts(keyMoved: true, listLost: true))
    #expect(!PairAgain.starts(keyMoved: true, listLost: false))
    #expect(!PairAgain.starts(keyMoved: false, listLost: true))
  }

  @Test("this Mac says to pair again until a Mac is paired, and not after")
  func stays() {
    #expect(PairAgain.stays(true, paired: 0))
    #expect(!PairAgain.stays(true, paired: 1))
    #expect(!PairAgain.stays(false, paired: 0))
  }
}
