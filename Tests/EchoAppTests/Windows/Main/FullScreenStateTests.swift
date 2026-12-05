import CoreGraphics
import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct FullScreenStateTests {
  private let window = CGRect(x: 196, y: 140, width: 1120, height: 728)
  private let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)
  private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
  private let home = CGRect(x: 238, y: 214, width: 1036, height: 580)

  private func room(_ size: CGSize, isFullScreen: Bool) -> CGSize {
    MainLayout.pictureRoom(window: size, isFullScreen: isFullScreen, band: .zero, chromeShare: 1)
  }

  private func inFullScreen() -> FullScreenState {
    var state = FullScreenState()
    _ = state.enter(from: window, within: visible, screen: 1, barStays: false)
    state.land(isFullScreen: true, band: .zero)
    return state
  }

  @Test("entering keeps the frame and screen it comes back to, and tells the first size macOS proposes once")
  func entering() {
    var state = FullScreenState()
    let atStart = state.enter(from: window, within: visible, screen: 1, barStays: false)
    let first = state.propose(screen.size, barStays: false)
    let again = state.propose(screen.size, barStays: false)
    state.land(isFullScreen: true, band: .zero)
    let afterLanding = state.propose(screen.size, barStays: false)
    #expect(atStart == nil)
    #expect(first == room(screen.size, isFullScreen: true))
    #expect(again == nil)
    #expect(afterLanding == nil)
    #expect(state.frameBeforeFullScreen == window)
    #expect(state.visibleBeforeFullScreen == visible)
  }

  @Test("a size macOS proposes just before the window sets off is told as it sets off")
  func proposedBefore() {
    var state = FullScreenState()
    let early = state.propose(screen.size, barStays: false)
    let atStart = state.enter(from: window, within: visible, screen: 1, barStays: false)
    #expect(early == nil)
    #expect(atStart == room(screen.size, isFullScreen: true))
  }

  @Test("an early proposal that turns out stale is told again with the size macOS proposes on the way in")
  func staleEarlyProposal() {
    var state = FullScreenState()
    let tile = CGSize(width: 754, height: 982)
    _ = state.propose(screen.size, barStays: false)
    _ = state.enter(from: window, within: visible, screen: 1, barStays: false)
    #expect(state.propose(tile, barStays: false) == room(tile, isFullScreen: true))
  }

  @Test("a title bar that stays takes its last band off the size told ahead")
  func bandAhead() {
    var state = FullScreenState()
    _ = state.enter(from: window, within: visible, screen: 1, barStays: true)
    state.land(isFullScreen: true, band: 66)
    _ = state.leave(from: screen.size, to: window.size)
    state.land(isFullScreen: false, band: .zero)
    _ = state.enter(from: window, within: visible, screen: 1, barStays: true)
    let told = state.propose(screen.size, barStays: true)
    #expect(told == MainLayout.pictureRoom(window: screen.size, isFullScreen: true, band: 66, chromeShare: 1))
  }

  @Test("leaving tells the room of the frame it goes to, and the chrome grows in with the window's move")
  func leaving() {
    var state = inFullScreen()
    let atStart = state.leave(from: screen.size, to: home.size)
    #expect(atStart == room(home.size, isFullScreen: false))
    #expect(state.chromeShare(window: screen.size) == 0)
    #expect(state.chromeShare(window: CGSize(width: 1274, height: 781)) == 0.5)
    #expect(state.chromeShare(window: home.size) == 1)
    state.land(isFullScreen: false, band: .zero)
    #expect(state.chromeShare(window: screen.size) == 1)
  }

  @Test("leaving as wide as the screen, the chrome grows in with the window's height")
  func leavingAsWide() {
    var state = inFullScreen()
    let tall = CGSize(width: screen.width, height: screen.height - 200)
    _ = state.leave(from: screen.size, to: tall)
    #expect(state.chromeShare(window: screen.size) == 0)
    #expect(state.chromeShare(window: CGSize(width: screen.width, height: screen.height - 100)) == 0.5)
    #expect(state.chromeShare(window: tall) == 1)
  }

  @Test("a refused exit followed by the real one lands once and keeps the frame from before full screen")
  func refusedThenExit() {
    var state = inFullScreen()
    _ = state.leave(from: screen.size, to: home.size)
    state.land(isFullScreen: false, band: .zero)
    let landedOnce = state
    state.land(isFullScreen: false, band: .zero)
    #expect(state == landedOnce)
    #expect(state.frameBeforeFullScreen == window)
  }

  @Test("the window is on its way from will to did, and lands where macOS says, refused or not")
  func landing() {
    var state = FullScreenState()
    _ = state.enter(from: window, within: visible, screen: 1, barStays: false)
    #expect(!state.hasLanded)
    #expect(state.isFullScreen)
    state.land(isFullScreen: false, band: .zero)
    #expect(state.hasLanded)
    #expect(!state.isFullScreen)
  }

  @Test("a title bar that stays keeps its band in full screen, measured again as it changes, and none outside")
  func band() {
    var state = inFullScreen()
    state.measure(band: 66)
    #expect(state.band == 66)
    _ = state.leave(from: screen.size, to: window.size)
    state.land(isFullScreen: false, band: .zero)
    state.measure(band: 52)
    #expect(state.band == .zero)
  }
}
