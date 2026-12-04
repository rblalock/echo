import CoreGraphics
import Testing

@testable import EchoApp

@MainActor
struct WindowShapeTests {
  // A 16:10 display under a 52 pt toolbar.
  private let shape = WindowShape(ratio: 0.625, toolbar: 52, smallest: 480)

  @Test("a corner dragged diagonally moves the window a little for each little move, never jumping back and forth")
  func cornerFollowsSmoothly() {
    var current = CGSize(width: 1000, height: 677)
    for step in 1...80 {
      // The size under the pointer, as AppKit proposes it: out from the corner at 45 degrees, off the shape's line.
      let pointer = CGFloat(step) * 4
      let proposed = CGSize(width: 1000 + pointer, height: 677 + pointer)
      let next = shape.size(for: proposed, from: current, corner: true)
      #expect(next.width >= current.width)
      #expect(next.width - current.width <= 6)
      current = next
    }
  }

  @Test("a corner gives the size of the display's shape nearest the one under the pointer")
  func cornerIsNearest() {
    let size = shape.size(for: CGSize(width: 1200, height: 852), from: CGSize(width: 1000, height: 677), corner: true)
    // 1200 by 800 of picture is off the shape's line; its nearest point there is 1222 by 764.
    #expect(size == CGSize(width: 1222, height: 816))
  }

  @Test("a bottom edge keeps the height it was dragged to, and a side keeps its width")
  func edgesKeepTheirLength() {
    let current = CGSize(width: 1000, height: 677)
    let taller = shape.size(for: CGSize(width: 1000, height: 727), from: current, corner: false)
    let wider = shape.size(for: CGSize(width: 1080, height: 677), from: current, corner: false)
    #expect(taller == CGSize(width: 1080, height: 727))
    #expect(wider == CGSize(width: 1080, height: 727))
  }

  @Test("no edge or corner makes the picture narrower than the least")
  func neverUnderTheLeast() {
    let current = CGSize(width: 500, height: 365)
    let tiny = CGSize(width: 100, height: 100)
    #expect(shape.size(for: tiny, from: current, corner: true) == CGSize(width: 480, height: 352))
    #expect(shape.size(for: tiny, from: current, corner: false) == CGSize(width: 480, height: 352))
  }

  @Test("a side or the bottom dragged never counts as a corner, and a diagonal step does")
  func cornerIsBothLengths() {
    let current = CGSize(width: 1000, height: 677)
    #expect(!WindowShape.dragsCorner(CGSize(width: 1040, height: 677), from: current))
    #expect(!WindowShape.dragsCorner(CGSize(width: 1000, height: 640), from: current))
    #expect(WindowShape.dragsCorner(CGSize(width: 1003, height: 681), from: current))
  }

  @Test("a bottom edge dragged under the least gives the least, in the display's shape")
  func heightUnderTheLeast() {
    let size = shape.size(for: CGSize(width: 500, height: 200), from: CGSize(width: 500, height: 365), corner: false)
    #expect(size == shape.least)
    #expect(shape.least == CGSize(width: 480, height: 352))
  }
}
