import CoreGraphics
import Testing

@testable import EchoApp

@MainActor
struct MainSessionTests {
  @Test("nothing goes to the other Mac while the window is changing Space")
  func coveredOnTheWay() {
    var session = MainSession(sidebar: SidebarFit(hidden: true))
    #expect(!session.coversPicture(onStage: true))
    _ = session.fullScreen.enter(from: .zero, within: nil, screen: 1, barStays: false)
    #expect(session.coversPicture(onStage: true))
  }

  @Test("control comes back by itself once the window has landed")
  func uncoveredOnLanding() {
    var session = MainSession(sidebar: SidebarFit(hidden: true))
    _ = session.fullScreen.enter(from: .zero, within: nil, screen: 1, barStays: false)
    session.fullScreen.land(isFullScreen: true, band: .zero)
    #expect(!session.coversPicture(onStage: true))
  }

  @Test("the question before switching covers the picture")
  func coveredByTheQuestion() {
    var session = MainSession(sidebar: SidebarFit(hidden: true))
    session.switching = SwitchAsk(choiceID: "Studio", visit: 1)
    #expect(session.coversPicture(onStage: true))
  }

  @Test(
    "Disconnect with the picture on the screen leaves full screen; any other event, or a visit ending by itself, doesn't"
  )
  func disconnect() {
    var session = MainSession(sidebar: SidebarFit(hidden: true))
    #expect(!session.leavesFullScreen(on: .leave, onStage: true))
    _ = session.fullScreen.enter(from: .zero, within: nil, screen: 1, barStays: false)
    #expect(!session.leavesFullScreen(on: .leave, onStage: true))
    session.fullScreen.land(isFullScreen: true, band: .zero)
    #expect(session.leavesFullScreen(on: .leave, onStage: true))
    #expect(!session.leavesFullScreen(on: .close, onStage: true))
    #expect(!session.leavesFullScreen(on: .leave, onStage: false))
  }
}
