import CoreGraphics
import Testing

@testable import EchoApp

@MainActor
struct PictureFitTests {
  @Test("the picture takes the display's shape, as large as fits")
  func shape() {
    let wide = PictureFit.frame(display: CGSize(width: 3024, height: 1964), in: CGSize(width: 1084, height: 664))
    #expect(wide.height == 664)
    #expect(abs(wide.width / wide.height - 3024.0 / 1964.0) < 0.01)
    let tall = PictureFit.frame(display: CGSize(width: 1000, height: 1000), in: CGSize(width: 1084, height: 664))
    #expect(tall.size == CGSize(width: 664, height: 664))
  }

  @Test("a picture smaller than its room is centred")
  func centred() {
    let frame = PictureFit.frame(display: CGSize(width: 1000, height: 1000), in: CGSize(width: 1084, height: 664))
    #expect(frame.origin == CGPoint(x: 210, y: 0))
  }
}
