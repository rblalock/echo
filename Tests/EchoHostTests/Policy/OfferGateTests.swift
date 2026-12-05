import EchoWire
import Testing

@testable import EchoHost

struct OfferGateTests {
  @Test("nothing is offered to a Mac that may not control this one now, or while the screen is locked")
  func offers() {
    #expect(OfferGate.offers(mayControl: true, locked: false))
    #expect(!OfferGate.offers(mayControl: false, locked: false))
    #expect(!OfferGate.offers(mayControl: true, locked: true))
  }

  @Test("a fetch of a number not standing, while locked, or from a Mac that may no longer control, is refused so")
  func refusal() throws {
    let fetch = try #require(FileFetch(id: 3))
    #expect(OfferGate.refusal(for: fetch, standing: 3, mayControl: true, locked: false) == nil)
    #expect(OfferGate.refusal(for: fetch, standing: 4, mayControl: true, locked: false) == .gone)
    #expect(OfferGate.refusal(for: fetch, standing: nil, mayControl: true, locked: false) == .gone)
    #expect(OfferGate.refusal(for: fetch, standing: 3, mayControl: true, locked: true) == .locked)
    #expect(OfferGate.refusal(for: fetch, standing: 3, mayControl: false, locked: false) == .notAllowed)
  }
}
