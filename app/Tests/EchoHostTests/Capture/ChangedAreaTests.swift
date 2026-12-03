import CoreGraphics
import Testing

@testable import EchoHost

struct ChangedAreaTests {
  @Test("overlapping rectangles count once, to the 32-pixel tile")
  func overlap() {
    let area = ChangedArea(
      [CGRect(x: 0, y: 0, width: 64, height: 64), CGRect(x: 32, y: 32, width: 64, height: 64)],
      width: 1_000,
      height: 1_000
    )
    #expect(area.pixels == 7 * 32 * 32)
  }

  @Test("a region redrawn by every capture of a scroll counts once over all of them")
  func scroll() {
    let region = [CGRect(x: 100, y: 100, width: 640, height: 320)]
    let one = ChangedArea(region, width: 2_000, height: 1_000)
    let captures = 0..<6
    let many = captures.reduce(one) { area, _ in area.union(ChangedArea(region, width: 2_000, height: 1_000)) }
    #expect(many.pixels == one.pixels)
    #expect(one.pixels >= 640 * 320)
  }

  @Test("no rectangles from macOS means the whole picture; a rectangle past the edge counts only inside it")
  func edges() {
    #expect(ChangedArea(nil, width: 100, height: 50).pixels == 5_000)
    #expect(ChangedArea([CGRect(x: 90, y: 40, width: 500, height: 500)], width: 100, height: 50).pixels == 2 * 32 * 32)
    #expect(ChangedArea([CGRect(x: 200, y: 200, width: 10, height: 10)], width: 100, height: 50).pixels == 0)
    #expect(ChangedArea([], width: 100, height: 50).pixels == 0)
  }

  @Test("a rectangle covering the picture is the whole picture, and stays so whatever is added")
  func whole() {
    let covered = ChangedArea([CGRect(x: 0, y: 0, width: 100, height: 50)], width: 100, height: 50)
    #expect(covered.pixels == 5_000)
    let more = covered.union(ChangedArea([CGRect(x: 0, y: 0, width: 32, height: 32)], width: 100, height: 50))
    #expect(more.pixels == 5_000)
  }

  @Test("pictures of two sizes, as across a resize, count as the whole picture together")
  func otherSize() {
    let small = ChangedArea([CGRect(x: 0, y: 0, width: 32, height: 32)], width: 100, height: 50)
    let large = ChangedArea([CGRect(x: 0, y: 0, width: 32, height: 32)], width: 200, height: 100)
    #expect(small.union(large).pixels == 5_000)
  }
}
