import CoreGraphics
import EchoWire
import Testing

@testable import EchoApp

@MainActor
struct WindowShapeTests {
  private let shape = WindowShape(ratio: 0.5, chrome: CGSize(width: 36, height: 64))
  private let display = DisplayInfo(
    id: 1,
    name: "D",
    pixelWidth: 2000,
    pixelHeight: 1000,
    pointWidth: 1000,
    pointHeight: 500
  )
  // The window's own room round the picture: 36 across, 80 down.
  private var points: WindowShape {
    WindowShape(display: display) ?? shape
  }

  @Test("the green button gives the window the picture's shape, as wide as the screen allows")
  func wide() {
    let size = shape.standard(within: CGSize(width: 1000, height: 2000))
    #expect(size == CGSize(width: 1000, height: 482 + 64))
  }

  @Test("on a short screen the height decides, and the picture keeps the display's shape")
  func short() {
    let size = shape.standard(within: CGSize(width: 2000, height: 564))
    #expect(size == CGSize(width: 1000 + 36, height: 564))
  }

  @Test("a window already in the display's shape is known by its picture, within a point")
  func fits() {
    #expect(shape.fits(CGSize(width: 1036, height: 564)))
    #expect(!shape.fits(CGSize(width: 1036, height: 600)))
  }

  @Test("the window's frame for a display is capped at the display's own size, round the frame it goes round")
  func capped() {
    let frame = CGRect(x: 1500, y: 1200, width: 1000, height: 600)
    let visible = CGRect(x: 0, y: 0, width: 4000, height: 3000)
    #expect(
      points.frame(for: display, around: frame, within: visible) == CGRect(x: 1482, y: 1210, width: 1036, height: 580)
    )
  }

  @Test("the window's frame for a display stays inside the screen at each edge")
  func keptOnScreen() {
    let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)
    let nearTopRight = CGRect(x: 1400, y: 800, width: 100, height: 100)
    let nearBottomLeft = CGRect(x: 0, y: 0, width: 20, height: 20)
    #expect(
      points.frame(for: display, around: nearTopRight, within: visible)
        == CGRect(x: 476, y: 364, width: 1036, height: 580)
    )
    #expect(
      points.frame(for: display, around: nearBottomLeft, within: visible)
        == CGRect(x: 0, y: 0, width: 1036, height: 580)
    )
  }

  @Test("the window's frame for a display is centred on the frame it goes round, and fits a small screen")
  func centred() {
    let frame = CGRect(x: 656, y: 372, width: 200, height: 200)
    #expect(
      points.frame(for: display, around: frame, within: CGRect(x: 0, y: 0, width: 1512, height: 944))
        == CGRect(x: 238, y: 182, width: 1036, height: 580)
    )
    let small = points.frame(for: display, around: frame, within: CGRect(x: 0, y: 0, width: 800, height: 600))
    #expect(small.size == CGSize(width: 800, height: 462))
  }
}
