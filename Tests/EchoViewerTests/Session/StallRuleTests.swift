import Testing

@testable import EchoViewer

struct StallRuleTests {
  @Test("a silence under three quarters of a second dials nothing")
  func short() {
    var rule = StallRule()
    #expect(rule.check(silentFor: .milliseconds(500), at: .seconds(10)) == .wait)
  }

  @Test(
    "a standby is dialled once the silence passes three quarters of a second, one at a time and one a second at most"
  )
  func dials() {
    var rule = StallRule()
    let first = rule.check(silentFor: .milliseconds(750), at: .seconds(10))
    let whileDialling = rule.check(silentFor: .milliseconds(1_000), at: .milliseconds(10_250))
    rule.failed()
    let tooSoon = rule.check(silentFor: .milliseconds(1_250), at: .milliseconds(10_500))
    let second = rule.check(silentFor: .milliseconds(1_750), at: .seconds(11))
    #expect(first == .dialStandby)
    #expect(whileDialling == .wait)
    #expect(tooSoon == .wait)
    #expect(second == .dialStandby)
  }

  @Test("a standby that connects while the link is still silent takes over, and one after it answered is let go")
  func takesOver() {
    var rule = StallRule()
    _ = rule.check(silentFor: .milliseconds(750), at: .seconds(10))
    let silent = rule.connected(silentFor: .milliseconds(900))
    _ = rule.check(silentFor: .milliseconds(800), at: .seconds(12))
    let answered = rule.connected(silentFor: .milliseconds(100))
    #expect(silent)
    #expect(!answered)
  }

  @Test("a link silent for more than five seconds is given up")
  func givesUp() {
    var rule = StallRule()
    #expect(rule.check(silentFor: .seconds(5), at: .seconds(10)) != .giveUp)
    #expect(rule.check(silentFor: .milliseconds(5_001), at: .seconds(11)) == .giveUp)
  }
}
