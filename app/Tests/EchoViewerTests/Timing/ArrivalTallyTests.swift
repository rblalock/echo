import Testing

@testable import EchoViewer

struct ArrivalTallyTests {
  private static let millisecond: UInt64 = 1_000_000

  @Test("frames within a few milliseconds of each other count as one clump")
  func clumps() {
    let tally = ArrivalTally()
    for at: UInt64 in [0, 1, 2, 20, 40, 41] {
      tally.arrived(at: at * Self.millisecond)
    }
    tally.arrived(at: 60 * Self.millisecond)
    tally.skipped()
    #expect(tally.line() == "7 arrived, clumps of 1/2/3/4+: 1/1/1/0, 1 skipped")
  }

  @Test("clumps of four or more share the last count")
  func largeClumps() {
    let tally = ArrivalTally()
    for at: UInt64 in [0, 1, 2, 3, 4, 30] {
      tally.arrived(at: at * Self.millisecond)
    }
    #expect(tally.line() == "6 arrived, clumps of 1/2/3/4+: 0/0/0/1, 0 skipped")
  }

  @Test("each line counts afresh, and a second with nothing arrived says nothing")
  func afresh() {
    let tally = ArrivalTally()
    tally.arrived(at: 0)
    _ = tally.line()
    #expect(tally.line() == nil)
  }
}
