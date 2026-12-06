import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct MacIconGuessTests {
  @Test("a name's words suggest its kind of Mac, and a MacBook Pro stays a laptop")
  func guess() {
    #expect(MacIcon.guess("Maya's iMac") == .iMac)
    #expect(MacIcon.guess("Studio Display") == .display)
    #expect(MacIcon.guess("Kaan's Mac Studio") == .macStudio)
    #expect(MacIcon.guess("mini-2") == .macMini)
    #expect(MacIcon.guess("Render Mac Pro") == .macPro)
    #expect(MacIcon.guess("Dominik's MacBook Pro") == .laptop)
    #expect(MacIcon.guess("isswork") == .laptop)
  }
}
