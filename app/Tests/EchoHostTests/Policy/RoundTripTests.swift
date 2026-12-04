import Testing

@testable import EchoHost

struct RoundTripTests {
  private static let millisecond: UInt64 = 1_000_000

  // The base after probes of these round trips, sent a quarter second apart.
  private static func base(_ trips: [UInt64], at times: [UInt64]? = nil) -> UInt64? {
    var roundTrip = RoundTrip()
    for (index, trip) in trips.enumerated() {
      let at = times?[index] ?? UInt64(index) * 250 * millisecond
      roundTrip.heard(trip * millisecond, at: at)
    }
    return roundTrip.base
  }

  @Test("the base is the quickest probe, so jitter never counts")
  func quickest() {
    #expect(Self.base([30, 20, 45, 22, 90]) == 20 * Self.millisecond)
  }

  @Test("a path that becomes slower for good is followed within about a second")
  func slower() {
    #expect(Self.base([20, 20, 130, 131, 132, 130]) == 130 * Self.millisecond)
  }

  @Test("probes held up by a stall come back together, and never pass for a slower path")
  func stall() {
    let back = UInt64(4_000) * Self.millisecond
    let times = [0, 250 * Self.millisecond, back, back + 1, back + 2, back + 3]
    #expect(Self.base([20, 20, 3_750, 3_500, 3_250, 3_000], at: times) == 20 * Self.millisecond)
  }

  @Test("a path a little slower for good, below what counts as slower at once, is taken after ten seconds")
  func renewed() {
    let trips = Array(repeating: UInt64(20), count: 4) + Array(repeating: UInt64(30), count: 44)
    #expect(Self.base(trips) == 30 * Self.millisecond)
  }

  @Test("when the base expires, the quickest probe since takes its place, not the last few, which jitter raises")
  func renewedByQuickest() {
    let probes = 0..<44
    let jittery: [UInt64] = probes.map { $0 % 4 == 0 ? 30 : 70 }
    #expect(Self.base([20] + jittery) == 30 * Self.millisecond)
  }

  @Test("the swing is read from the last few seconds of probes: frequent spikes, as Wi-Fi's, count; a rare one doesn't")
  func jitter() {
    let rare: [UInt64] = [10, 12, 11, 90, 10, 13, 11, 11, 10, 12]
    let frequent: [UInt64] = [10, 60, 11, 90, 10, 70, 120, 11, 10, 80]
    #expect(Self.swing(rare) == 2 * Self.millisecond)
    #expect(Self.swing(frequent) == 70 * Self.millisecond)
    #expect(RoundTrip().jitter == 0)
  }

  @Test("the usual round trip is the least of the last few seconds with the path's swing, though the base moved up")
  func usual() {
    var roundTrip = RoundTrip()
    #expect(roundTrip.usual == nil)
    // One probe in five on the least, the rest held by a radio: four slow in a row move the base up to them.
    for index: UInt64 in 0..<20 {
      let trip = index % 5 == 0 ? 5 : 105 + index
      roundTrip.heard(trip * Self.millisecond, at: index * 250 * Self.millisecond)
    }
    #expect(roundTrip.base.map { $0 > 100 * Self.millisecond } == true)
    #expect(roundTrip.usual == 119 * Self.millisecond)
  }

  private static func swing(_ trips: [UInt64]) -> UInt64 {
    var roundTrip = RoundTrip()
    for (index, trip) in trips.enumerated() {
      roundTrip.heard(trip * millisecond, at: UInt64(index) * 250 * millisecond)
    }
    return roundTrip.jitter
  }
}
