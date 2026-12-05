import Testing

@testable import EchoApp

@MainActor
struct HintMomentTests {
  private func moment(pulse: Int = 0, watching: Bool = true, hasScreen: Bool = true, visit: Int = 1) -> HintMoment {
    HintMoment(visit: visit, pulse: pulse, watching: watching, hasScreen: hasScreen)
  }

  private func replays(_ next: HintMoment, after before: HintMoment?) -> Bool {
    next.replaysHint(after: before)
  }

  @Test("the hint plays again as the picture takes the screen while watching, but not while controlling")
  func takesScreen() {
    #expect(replays(moment(), after: moment(hasScreen: false)))
    #expect(!replays(moment(watching: false), after: moment(watching: false, hasScreen: false)))
  }

  @Test("while the picture has the screen, a click or a key while watching plays the hint again")
  func click() {
    #expect(replays(moment(pulse: 1), after: moment()))
    #expect(!replays(moment(), after: moment()))
  }

  @Test("giving control back while the picture has the screen plays the hint again")
  func givenBack() {
    #expect(replays(moment(), after: moment(watching: false)))
  }

  @Test("in a window, or for a visit's first picture, the hint doesn't play again")
  func notAgain() {
    #expect(!replays(moment(pulse: 1, hasScreen: false), after: moment(hasScreen: false)))
    #expect(!replays(moment(visit: 2), after: moment()))
    #expect(!replays(moment(), after: nil))
  }
}
