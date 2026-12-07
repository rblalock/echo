import Testing

@testable import EchoHost

struct IdleRuleTests {
  private let now = Duration.seconds(1_000)

  @Test(
    "sharing closes for an update only once nothing runs, waits or is held, and the last viewer stopped coming back"
  )
  func answer() {
    #expect(IdleRule.answer(busy: false, holding: false, lastEnded: nil, now: now) == .closed)
    #expect(IdleRule.answer(busy: true, holding: false, lastEnded: nil, now: now) == .retry(after: IdleRule.busyRetry))
    #expect(IdleRule.answer(busy: false, holding: true, lastEnded: nil, now: now) == .retry(after: IdleRule.busyRetry))
    let recently = now - IdleRule.comeBack + .seconds(1)
    #expect(IdleRule.answer(busy: false, holding: false, lastEnded: recently, now: now) == .retry(after: .seconds(1)))
    #expect(IdleRule.answer(busy: false, holding: false, lastEnded: now - IdleRule.comeBack, now: now) == .closed)
  }
}
