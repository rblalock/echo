import CoreGraphics
import Testing

@testable import EchoHost

struct PointerMapTests {
  private let display = CGRect(x: 1728, y: -200, width: 2560, height: 1440)

  @Test("the corners land inside the display, on a display that isn't at the origin")
  func corners() {
    #expect(PointerMap.point(x: 0, y: 0, on: display) == CGPoint(x: 1728, y: -200))
    let far = PointerMap.point(x: 65535, y: 65535, on: display)
    #expect(far.map { $0.x < 1728 + 2560 && $0.y < -200 + 1440 } == true)
  }

  @Test("a position keeps its fraction of a point, so one-point targets are hit at every position")
  func exact() {
    for pixel in 0..<1512 {
      let fraction = Double(pixel) / 1511 * 65535
      let x = UInt16(fraction.rounded())
      let point = PointerMap.point(x: x, y: 0, on: CGRect(x: 0, y: 0, width: 1512, height: 982))
      #expect(point.map { abs($0.x - Double(pixel) * 1512 / 1511) < 0.02 } == true)
    }
  }

  @Test("a display that isn't there takes no input")
  func gone() {
    #expect(PointerMap.point(x: 0, y: 0, on: .zero) == nil)
  }
}
