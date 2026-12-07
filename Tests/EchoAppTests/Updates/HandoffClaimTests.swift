import Foundation
import Testing

@testable import EchoApp

struct HandoffClaimTests {
  private let id = UUID()

  @Test("an update's identifier counts for nothing once no install it names is pending, as at a login after it")
  func noneUnderWay() {
    #expect(HandoffClaim.of(asked: id, underWay: nil, swapped: true, withdrawn: false, registered: false) == .ordinary)
    #expect(
      HandoffClaim.of(asked: id, underWay: UUID(), swapped: true, withdrawn: true, registered: false) == .ordinary
    )
  }

  @Test("a copy opened after its update gave up on it quits")
  func late() {
    #expect(HandoffClaim.of(asked: id, underWay: id, swapped: true, withdrawn: true, registered: true) == .late)
    #expect(HandoffClaim.of(asked: id, underWay: id, swapped: false, withdrawn: true, registered: false) == .late)
  }

  @Test("only the new copy, swapped in and not yet registered, takes over")
  func takesOver() {
    #expect(HandoffClaim.of(asked: id, underWay: id, swapped: true, withdrawn: false, registered: false) == .takeOver)
    #expect(HandoffClaim.of(asked: id, underWay: id, swapped: false, withdrawn: false, registered: false) == .ordinary)
    #expect(HandoffClaim.of(asked: id, underWay: id, swapped: true, withdrawn: false, registered: true) == .ordinary)
  }
}
