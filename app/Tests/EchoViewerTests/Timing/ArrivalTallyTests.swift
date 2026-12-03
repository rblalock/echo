import Testing

@testable import EchoViewer

struct ArrivalTallyTests {
  private static let millisecond: UInt64 = 1_000_000

  @Test("a second's line says how many arrived, how they clumped and how many were not drawn")
  func line() {
    let tally = ArrivalTally()
    for at: UInt64 in [0, 1, 2, 20, 40, 41, 60] {
      tally.arrived(at: at * Self.millisecond)
    }
    tally.skipped()
    #expect(tally.line() == "7 arrived, clumps of 1/2/3/4+: 1/1/1/0, 1 skipped")
  }

  @Test("each line counts afresh, and a second with nothing arrived says nothing")
  func afresh() {
    let tally = ArrivalTally()
    tally.arrived(at: 0)
    _ = tally.line()
    #expect(tally.line() == nil)
  }
}
