import Testing

@testable import EchoHost

struct StreamSizeTests {
  @Test("the stream is never larger than the display, even in a larger window")
  func neverLarger() {
    let size = StreamSize(display: (3456, 2234), viewport: (5000, 4000))
    #expect(size.width == 3456)
    #expect(size.height == 2234)
  }

  @Test("a window locked to the display's shape gets a stream of exactly its pixels, at every width")
  func exactPixels() {
    for points in stride(from: 400, through: 1727, by: 1) {
      let width = points * 2
      let exact = Double(points) * 2234 / 3456
      let height = Int(exact.rounded()) * 2
      let size = StreamSize(display: (3456, 2234), viewport: (width, height))
      #expect(size.width == width && size.height == height, "at \(width)×\(height) the stream is \(size)")
    }
  }

  @Test("a window of another shape gets the display's shape inside it, with even sides")
  func otherShape() {
    let size = StreamSize(display: (3456, 2234), viewport: (1729, 2000))
    #expect(size.width == 1728)
    #expect(size.height == 1116)
  }
}
