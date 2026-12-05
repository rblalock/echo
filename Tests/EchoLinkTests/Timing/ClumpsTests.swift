import EchoLink
import Testing

struct ClumpsTests {
  private static let millisecond: UInt64 = 1_000_000

  private static func clumps(at times: [UInt64]) -> Clumps {
    var clumps = Clumps()
    for at in times {
      clumps.add(at: at * millisecond)
    }
    return clumps
  }

  @Test("frames within a few milliseconds of each other count as one clump")
  func together() {
    var clumps = Self.clumps(at: [0, 1, 2, 20, 40, 41, 60])
    #expect(clumps.take() == "1/1/1/0")
  }

  @Test("clumps of four or more share the last count")
  func large() {
    var clumps = Self.clumps(at: [0, 1, 2, 3, 4, 30])
    #expect(clumps.take() == "0/0/0/1")
  }

  @Test("the counts start over each time, and a clump still going counts next time")
  func takeStartsOver() {
    var clumps = Self.clumps(at: [0, 1])
    #expect(clumps.take() == "0/0/0/0")
    clumps.add(at: 20 * Self.millisecond)
    #expect(clumps.take() == "0/1/0/0")
    #expect(clumps.take() == "0/0/0/0")
  }

  @Test("a time before the last counts with it rather than stopping the count")
  func backwards() {
    var clumps = Self.clumps(at: [10, 9, 20])
    #expect(clumps.take() == "0/1/0/0")
  }
}
