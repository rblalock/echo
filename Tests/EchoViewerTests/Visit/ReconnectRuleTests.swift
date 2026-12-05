import EchoLink
import Testing

@testable import EchoViewer

struct ReconnectRuleTests {
  private let rule = ReconnectRule()

  private func next(
    after error: LinkError,
    wasIn: Bool = true,
    stopped: Bool = false,
    reopening: Bool = false,
    since: Duration = .zero,
    tries: Int = 1,
    givenUp: Bool = false
  ) -> ReconnectRule.Step {
    rule.next(
      after: error,
      wasIn: wasIn,
      stopped: stopped,
      reopening: reopening,
      since: since,
      tries: tries,
      givenUp: givenUp
    )
  }

  @Test("a drop after the Mac let this one in is tried again every two seconds, for two minutes")
  func retries() {
    #expect(next(after: .closed) == .retry(after: .seconds(2)))
    #expect(next(after: .unreachable("a"), since: .seconds(119)) == .retry(after: .seconds(2)))
  }

  @Test("two minutes of tries after a drop end as a lost connection, not as never reached")
  func lostAfterTwoMinutes() {
    #expect(next(after: .unreachable("a"), since: .seconds(120)) == .end(.cantReach(afterDrop: true)))
    #expect(next(after: .unreachable("a"), wasIn: false) == .end(.cantReach(afterDrop: false)))
  }

  @Test("the first try after a drop goes at once, but after a link given up it waits, as standbys were tried already")
  func firstAtOnce() {
    #expect(next(after: .closed, tries: 0) == .retry(after: .zero))
    #expect(next(after: .closed, tries: 0, givenUp: true) == .retry(after: .seconds(2)))
  }

  @Test("Stop there ends the visit, never a reconnect")
  func stopped() {
    #expect(next(after: .closed, stopped: true) == .end(.stopped))
  }

  @Test("a Mac that never let this one in, said no, or answered with another key ends the visit at once")
  func neverIn() {
    #expect(next(after: .declined("a")) == .end(.notApproved))
    #expect(next(after: .otherKey("a")) == .end(.otherKey))
  }

  @Test("an end while Echo reopens there is tried again every two seconds, never at once, for two minutes")
  func reopening() {
    #expect(next(after: .closed, stopped: true, reopening: true, tries: 0) == .retry(after: .seconds(2)))
    #expect(next(after: .unreachable("a"), reopening: true, since: .seconds(119)) == .retry(after: .seconds(2)))
    #expect(
      next(after: .unreachable("a"), reopening: true, since: .seconds(120)) == .end(.cantReach(afterDrop: true))
    )
    // The copy reopened there answers for itself: a no is a no.
    #expect(next(after: .declined("a"), reopening: true) == .end(.notApproved))
  }

  @Test("an end is a reopen only when it follows Screen Recording off there")
  func reopens() {
    var watching = Watching(name: "a")
    watching.note(.ended)
    #expect(!ReconnectRule.reopens(watching))
    watching.note(.screenRecordingOff)
    #expect(ReconnectRule.reopens(watching))
    #expect(!ReconnectRule.reopens(nil))
  }
}
