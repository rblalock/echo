import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct VisitMacsTests {
  @Test("a visit names and draws the other Mac as chosen for it, keeps its own name for pairing, and draws this Mac's")
  func chosen() {
    var looks = MacLooks()
    looks.keep(MacLook(name: "Desk", icon: .macMini), for: "key AAAA")
    looks.thisMac = MacLook(icon: .macPro)
    let macs = VisitMacs(own: "isswork", id: "key AAAA", thisMac: "Home", looks: looks)
    #expect(macs == VisitMacs(name: "Desk", ownName: "isswork", icon: .macMini, thisMac: "Home", thisMacIcon: .macPro))
  }
}
