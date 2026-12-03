import EchoLink
import Testing

@testable import EchoApp

@MainActor
struct ReconnectRuleTests {
  private let rule = ReconnectRule()

  @Test("a drop after the Mac let this one in is tried again every two seconds, for two minutes")
  func retries() {
    #expect(
      rule.next(after: .closed, wasIn: true, stopped: false, since: .zero, tries: 1) == .retry(after: .seconds(2))
    )
    #expect(
      rule.next(after: .unreachable("a"), wasIn: true, stopped: false, since: .seconds(119), tries: 1)
        == .retry(after: .seconds(2))
    )
    #expect(
      rule.next(after: .unreachable("a"), wasIn: true, stopped: false, since: .seconds(120), tries: 1)
        == .end(.cantReach)
    )
  }

  @Test("the first try after a drop goes at once, as most drops are a link that died while the path is fine")
  func firstAtOnce() {
    #expect(rule.next(after: .closed, wasIn: true, stopped: false, since: .zero, tries: 0) == .retry(after: .zero))
  }

  @Test("Stop there ends the visit, never a reconnect")
  func stopped() {
    #expect(rule.next(after: .closed, wasIn: true, stopped: true, since: .zero, tries: 1) == .end(.stopped))
  }

  @Test("a Mac that never let this one in, said no, or answered with another key ends the visit at once")
  func neverIn() {
    #expect(
      rule.next(after: .unreachable("a"), wasIn: false, stopped: false, since: .zero, tries: 1) == .end(.cantReach)
    )
    #expect(rule.next(after: .declined("a"), wasIn: true, stopped: false, since: .zero, tries: 1) == .end(.notApproved))
    #expect(rule.next(after: .otherKey("a"), wasIn: true, stopped: false, since: .zero, tries: 1) == .end(.otherKey))
  }
}
