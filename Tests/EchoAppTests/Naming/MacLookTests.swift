import EchoUI
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct MacLookTests {
  @Test("with no icon chosen, a Mac is drawn as the name shown suggests")
  func iconFollowsTheNameShown() {
    let named = MacLook(name: "Studio")
    let chosen = MacLook(name: "Studio", icon: .macMini)
    #expect(named.shownIcon(own: "Kaan's Mac") == .macStudio)
    #expect(chosen.shownIcon(own: "Kaan's Mac") == .macMini)
  }

  @Test("an icon this version doesn't draw reads as automatic, keeping the name")
  func unknownIcon() throws {
    let saved = Data(#"{"name":"Studio","icon":"macpro.gen9"}"#.utf8)
    let decoder = JSONDecoder()
    let look = try decoder.decode(MacLook.self, from: saved)
    #expect(look == MacLook(name: "Studio"))
  }
}
