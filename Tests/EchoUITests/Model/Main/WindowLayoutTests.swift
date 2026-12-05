import Testing

@testable import EchoUI

struct WindowLayoutTests {
  private let locked = StageState.message(ViewerMessage(title: "Locked", body: ""))

  @Test("a window is a window whatever shows in it")
  func window() {
    #expect(WindowLayout(isFullScreen: false, isOnStage: true, stage: .picture) == .window)
    #expect(WindowLayout(isFullScreen: false, isOnStage: false, stage: locked) == .window)
  }

  @Test("full screen with no picture on the stage keeps the sidebar and the card")
  func screen() {
    let layout = WindowLayout(isFullScreen: true, isOnStage: false, stage: locked)
    #expect(layout == .screen)
    #expect(!layout.stageTakesScreen)
  }

  @Test("full screen with a picture on the stage gives it the screen, the header in the bar")
  func picture() {
    let layout = WindowLayout(isFullScreen: true, isOnStage: true, stage: .picture)
    #expect(layout == .picture)
    #expect(layout.stageTakesScreen)
    #expect(layout.headerRidesInBar)
  }

  @Test("a message on the stage in full screen takes the screen and draws its own header")
  func message() {
    let layout = WindowLayout(isFullScreen: true, isOnStage: true, stage: locked)
    #expect(layout == .message)
    #expect(layout.stageTakesScreen)
    #expect(!layout.headerRidesInBar)
  }
}
