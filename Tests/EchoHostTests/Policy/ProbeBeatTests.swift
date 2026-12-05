import Testing

@testable import EchoHost

struct ProbeBeatTests {
  @Test("the picture hears one probe in five, a quarter second apart, as its pacing was tuned on")
  func beat() {
    let probes: ClosedRange<UInt32> = 1...10
    let timing = probes.filter(ProbeBeat.timesPicture)
    #expect(timing == [5, 10])
    #expect(ProbeBeat.interval * (timing[1] - timing[0]) == .milliseconds(250))
  }
}
