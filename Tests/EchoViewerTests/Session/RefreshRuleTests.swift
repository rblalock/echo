import EchoLink
import Testing

@testable import EchoViewer

struct RefreshRuleTests {
  private func reading(probeTimeout: Duration, least: Duration = .milliseconds(5)) -> LinkHealth {
    LinkHealth(smoothed: probeTimeout, least: least, variance: .zero, resent: 0)
  }

  @Test("a short path whose probe timeout stays past 1.5 s for 2 s is poisoned, said once until it clears")
  func poisoned() {
    var rule = RefreshRule()
    let start = rule.read(reading(probeTimeout: .seconds(3)), at: .seconds(10))
    let soon = rule.read(reading(probeTimeout: .seconds(3)), at: .seconds(11))
    let lasting = rule.read(reading(probeTimeout: .seconds(3)), at: .seconds(12))
    let again = rule.read(reading(probeTimeout: .seconds(3)), at: .seconds(13))
    _ = rule.read(reading(probeTimeout: .milliseconds(50)), at: .seconds(14))
    let swing = rule.read(reading(probeTimeout: .seconds(3)), at: .seconds(15))
    #expect(!start && !soon && lasting && !again && !swing)
  }

  @Test("a long path's own long probe timeout is never taken for poison")
  func longPath() {
    var rule = RefreshRule()
    var poisoned = false
    for second in 0..<5 {
      poisoned =
        poisoned || rule.read(reading(probeTimeout: .seconds(2), least: .milliseconds(200)), at: .seconds(second))
    }
    #expect(!poisoned)
  }
}
