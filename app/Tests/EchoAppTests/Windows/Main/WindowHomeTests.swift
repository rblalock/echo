import CoreGraphics
import EchoWire
import Testing

@testable import EchoApp

@MainActor
struct WindowHomeTests {
  private let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)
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

  @Test("leaving mid-visit keeps the frame macOS gives back when it already has the Mac's shape")
  func keepsShape() {
    let given = CGRect(x: 200, y: 100, width: 1036, height: 580)
    #expect(WindowHome.frame(given: given, visible: visible, display: display) == given)
  }

  @Test("a display that changed shape in full screen gives the window that shape on the way out")
  func newShape() {
    let given = CGRect(x: 200, y: 100, width: 1036, height: 580)
    let home = WindowHome.frame(given: given, visible: visible, display: wider)
    #expect(home == CGRect(x: 0, y: 165.5, width: 1512, height: 449))
  }

  @Test("a visit that began in full screen gives the window the Mac's shape round the frame macOS gives back")
  func beganInFullScreen() {
    let given = CGRect(x: 196, y: 140, width: 1120, height: 728)
    #expect(
      WindowHome.frame(given: given, visible: visible, display: display)
        == CGRect(x: 238, y: 214, width: 1036, height: 580)
    )
  }

  @Test("with no picture at Fit, as at 100% or after the visit ended, the window keeps the frame macOS gives back")
  func noPicture() {
    let given = CGRect(x: 196, y: 140, width: 1120, height: 728)
    #expect(WindowHome.frame(given: given, visible: visible, display: nil) == given)
  }

  @Test("a frame that no longer lies on the screen is moved as little as keeps it there")
  func keptOnScreen() {
    let given = CGRect(x: 2000, y: 600, width: 1120, height: 728)
    let kept = WindowHome.frame(given: given, visible: visible, display: nil)
    #expect(kept == CGRect(x: 392, y: 216, width: 1120, height: 728))
  }
}
