import Testing

@testable import EchoLink

struct LinkHealthTests {
  @Test("the probe timeout is the smoothed round trip and four times its swing")
  func probeTimeout() {
    let health = LinkHealth(
      smoothed: .milliseconds(617),
      least: .milliseconds(5),
      variance: .milliseconds(1_118),
      resent: 0
    )
    #expect(health.probeTimeout == .milliseconds(5_089))
  }
}
