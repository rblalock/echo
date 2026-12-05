import CoreGraphics
import Testing

@testable import EchoApp

struct FramePathTests {
  private let path = FramePath(
    from: CGRect(x: 0, y: 0, width: 1512, height: 982),
    to: CGRect(x: 125, y: 79, width: 1262, height: 872),
    duration: 0.5
  )

  @Test("the way starts at the frame it sets off from and ends exactly at the frame it goes to, and stays there")
  func ends() {
    #expect(path.frame(at: 0) == path.from)
    #expect(path.frame(at: path.duration) == path.to)
    #expect(path.frame(at: path.duration * 2) == path.to)
  }

  @Test("it moves one way only, most of it early, as the strong curve eases out")
  func easesOut() {
    let moments = stride(from: 0.0, through: path.duration, by: path.duration / 50)
    let widths = moments.map { path.frame(at: $0).width }
    let steps = zip(widths, widths.dropFirst())
    #expect(steps.allSatisfy { $0 >= $1 })
    let half = path.frame(at: path.duration / 2).width
    #expect(path.from.width - half > (path.from.width - path.to.width) * 0.75)
  }

  @Test("with no time to take, it is at the frame it goes to at once")
  func noTime() {
    let atOnce = FramePath(from: path.from, to: path.to, duration: 0)
    #expect(atOnce.frame(at: 0) == path.to)
  }
}
