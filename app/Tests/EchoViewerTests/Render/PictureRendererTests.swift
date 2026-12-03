import Testing

@testable import EchoViewer

struct PictureRendererTests {
  @Test("a picture of the drawable's size is drawn pixel for pixel, centred")
  func exact() {
    let area = PictureRenderer.area(of: (3022, 1962), in: (3024, 1964), exact: true)
    #expect(area.x == 1)
    #expect(area.width == 3022)
    #expect(!area.fills)
  }

  @Test("a picture of another shape is fitted with bars, never stretched, as in full screen")
  func letterbox() {
    let area = PictureRenderer.area(of: (3024, 1964), in: (3456, 2234), exact: false)
    #expect(abs(area.width / area.height - 3024.0 / 1964.0) < 0.002)
    #expect(area.height <= 2234)
    #expect(area.width <= 3456)
    #expect(area.x >= 0)
  }

  @Test("a picture of the same shape fills the drawable")
  func fills() {
    #expect(PictureRenderer.area(of: (1512, 982), in: (3024, 1964), exact: false).fills)
  }
}
