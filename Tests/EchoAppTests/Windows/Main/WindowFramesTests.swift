import CoreGraphics
import EchoWire
import Testing

@testable import EchoApp

@MainActor
struct WindowFramesTests {
  private let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)
  private let window = CGRect(x: 196, y: 140, width: 1120, height: 728)
  private let grown = CGRect(x: 238, y: 214, width: 1036, height: 580)
  private let display = DisplayInfo(
    id: 1,
    name: "D",
    pixelWidth: 2000,
    pixelHeight: 1000,
    pointWidth: 1000,
    pointHeight: 500
  )
  private let wider = DisplayInfo(
    id: 2,
    name: "W",
    pixelWidth: 4000,
    pixelHeight: 1000,
    pointWidth: 2000,
    pointHeight: 500
  )

  @Test("growing keeps the frame from before the visit, and a frame taken meanwhile is where the window comes to rest")
  func grow() {
    var frames = WindowFrames()
    frames.grow(from: window, to: grown)
    #expect(frames.beforeVisit == window)
    #expect(frames.resting(CGRect(x: 210, y: 170, width: 1080, height: 650)) == grown)
    frames.arrive(at: grown)
    frames.grow(from: grown, to: CGRect(x: 0, y: 0, width: 1512, height: 449))
    #expect(frames.beforeVisit == window)
  }

  @Test("going back gives the frame from before the visit once, while it lies on the screen")
  func goBack() {
    var frames = WindowFrames()
    frames.grow(from: window, to: grown)
    frames.arrive(at: grown)
    #expect(frames.goBack(within: visible) == window)
    #expect(frames.goBack(within: visible) == nil)
  }

  @Test("a frame that no longer lies on its screen is not gone back to, and is spent")
  func offScreen() {
    var frames = WindowFrames()
    frames.grow(from: CGRect(x: 2000, y: 140, width: 1120, height: 728), to: grown)
    #expect(frames.goBack(within: visible) == nil)
    #expect(frames.beforeVisit == nil)
  }

  @Test("a new visit during the slide back keeps the frame it goes back to, not one half way")
  func newVisitWhileGoingBack() {
    var frames = WindowFrames()
    frames.grow(from: window, to: grown)
    frames.arrive(at: grown)
    _ = frames.goBack(within: visible)
    frames.grow(from: CGRect(x: 210, y: 170, width: 1080, height: 650), to: grown)
    #expect(frames.beforeVisit == window)
  }

  @Test("a visit that began in full screen takes the frame macOS gives back as its frame from before")
  func beganInFullScreen() {
    var frames = WindowFrames()
    let home = frames.chooseExitFrame(given: window, visible: visible, display: display, hasVisit: true)
    #expect(home == grown)
    #expect(frames.beforeVisit == window)
  }

  @Test("asking again on a refused exit answers the same and keeps the frame from before the visit")
  func refusedExit() {
    var frames = WindowFrames()
    frames.grow(from: CGRect(x: 100, y: 100, width: 800, height: 600), to: grown)
    frames.arrive(at: grown)
    let first = frames.chooseExitFrame(given: grown, visible: visible, display: display, hasVisit: true)
    let second = frames.chooseExitFrame(given: grown, visible: visible, display: display, hasVisit: true)
    #expect(first == second)
    #expect(frames.beforeVisit == CGRect(x: 100, y: 100, width: 800, height: 600))
  }

  @Test("leaving keeps the frame the window goes to until it lands, then nothing of it")
  func exitFrame() {
    var frames = WindowFrames()
    let home = frames.chooseExitFrame(given: window, visible: visible, display: display, hasVisit: true)
    #expect(frames.exitFrame == home)
    _ = frames.land(isFullScreen: false, display: display, hasVisit: true)
    #expect(frames.exitFrame == nil)
  }

  @Test("landing stays, grows to a picture that changed shape on the way, or goes back once the visit ended")
  func land() {
    var frames = WindowFrames()
    _ = frames.chooseExitFrame(given: window, visible: visible, display: display, hasVisit: true)
    #expect(frames.land(isFullScreen: false, display: display, hasVisit: true) == .stay)
    _ = frames.chooseExitFrame(given: window, visible: visible, display: display, hasVisit: true)
    #expect(frames.land(isFullScreen: false, display: wider, hasVisit: true) == .grow(wider))
    _ = frames.chooseExitFrame(given: window, visible: visible, display: display, hasVisit: true)
    // The visit ended on the way, after the frame was chosen for its picture.
    #expect(frames.land(isFullScreen: false, display: nil, hasVisit: false) == .goBack)
    _ = frames.chooseExitFrame(given: window, visible: visible, display: display, hasVisit: true)
    #expect(frames.land(isFullScreen: true, display: nil, hasVisit: false) == .stay)
  }

  @Test("with the visit ended in full screen, leaving goes straight to the frame from before it, which is then spent")
  func endedInFullScreen() {
    var frames = WindowFrames()
    frames.grow(from: window, to: grown)
    frames.arrive(at: grown)
    let home = frames.chooseExitFrame(given: grown, visible: visible, display: nil, hasVisit: false)
    #expect(home == window)
    #expect(frames.land(isFullScreen: false, display: nil, hasVisit: false) == .stay)
    #expect(frames.beforeVisit == nil)
  }

  @Test("a refused exit keeps the frame from before the visit for the real one")
  func refusedExitKeepsBeforeVisit() {
    var frames = WindowFrames()
    frames.grow(from: window, to: grown)
    frames.arrive(at: grown)
    _ = frames.chooseExitFrame(given: grown, visible: visible, display: nil, hasVisit: false)
    #expect(frames.land(isFullScreen: true, display: nil, hasVisit: false) == .stay)
    #expect(frames.beforeVisit == window)
  }
}
