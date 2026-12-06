import EchoLink
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct MacLooksTests {
  private let work = PairedMac(
    name: "work",
    address: "work.local",
    key: KeyHash(bytes: Data("work".utf8)),
    mayConnectHere: false
  )

  @Test("a Mac named before it was paired takes that name by its key, and its address gives it to no other Mac")
  func namedBeforePairing() {
    var looks = MacLooks()
    looks.keep(MacLook(name: "Work"), for: "work.local")
    looks.adopt([work])
    #expect(looks.look(of: work).name == "Work")
    #expect(looks.look("work.local") == MacLook())
    looks.keep(MacLook(name: "Desk"), for: "work.local")
    looks.adopt([work])
    #expect(looks.look(of: work).name == "Work")
  }

  @Test("a look with nothing chosen is no look, and forgetting a Mac drops its look and its address's")
  func emptyAndForgotten() {
    var looks = MacLooks()
    let id = ListedMac.choiceID(key: work.key)
    looks.keep(MacLook(name: "Work"), for: "work.local")
    looks.keep(MacLook(icon: .macMini), for: id)
    looks.forget(id, at: "work.local")
    #expect(looks == MacLooks())
    looks.keep(MacLook(), for: id)
    #expect(looks == MacLooks())
  }
}
