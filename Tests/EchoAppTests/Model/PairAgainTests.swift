import EchoLink
import Testing

@testable import EchoApp

@MainActor
struct PairAgainTests {
  @Test("a launch says a key made anew over a lost list, either loss of the list, and nothing when all was read")
  func starts() {
    #expect(PairAgain.starts(keyMoved: true, loss: .missing) == .pairAgain)
    #expect(PairAgain.starts(keyMoved: false, loss: .missing) == .listLost)
    #expect(PairAgain.starts(keyMoved: false, loss: .damaged) == .listLost)
    #expect(PairAgain.starts(keyMoved: false, loss: nil) == nil)
  }

  @Test("this Mac says to pair again until a Mac is paired, and not after")
  func stays() {
    #expect(PairAgain.stays(true, paired: 0))
    #expect(!PairAgain.stays(true, paired: 1))
    #expect(!PairAgain.stays(false, paired: 0))
  }
}
