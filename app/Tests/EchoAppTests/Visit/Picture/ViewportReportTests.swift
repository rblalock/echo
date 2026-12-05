import EchoWire
import Testing

@testable import EchoApp

@MainActor
struct ViewportReportTests {
  private let small = Viewport(display: 1, width: 1600, height: 1000)
  private let large = Viewport(display: 1, width: 2400, height: 1500)

  @Test("a viewport is told once, as telling it again would restart the picture there")
  func once() {
    var report = ViewportReport()
    #expect(report.next(small) == small)
    #expect(report.next(small) == nil)
    #expect(report.next(large) == large)
  }

  @Test("a new session, or the picture asked for again, tells the same viewport again")
  func again() {
    var report = ViewportReport()
    _ = report.next(small)
    report.newSession()
    #expect(report.next(small) == small)
    report.ask()
    #expect(report.next(small) == small)
  }

  @Test("nothing is told while held, and once let go only the size it went to")
  func held() {
    var report = ViewportReport()
    _ = report.next(small)
    report.hold(.resizing)
    #expect(report.next(large) == nil)
    report.release(.resizing)
    #expect(report.next(large) == large)
  }

  @Test("the picture asked for while held is asked for once let go, even at the same size")
  func askedWhileHeld() {
    var report = ViewportReport()
    _ = report.next(small)
    report.hold(.resizing)
    report.ask()
    #expect(report.next(small) == nil)
    report.release(.resizing)
    #expect(report.next(small) == small)
  }

  @Test("a resize ending lets nothing go while the window still enters full screen")
  func holdsApart() {
    var report = ViewportReport()
    _ = report.next(small)
    report.hold(.fullScreen)
    report.hold(.resizing)
    report.release(.resizing)
    #expect(report.next(large) == nil)
    report.release(.fullScreen)
    #expect(report.next(large) == large)
  }

  @Test("the size the window grows to is told before it sets off, and not again once it gets there")
  func ahead() {
    var report = ViewportReport()
    _ = report.next(small)
    report.hold(.fitting)
    #expect(report.ahead(large) == large)
    #expect(report.next(large) == nil)
    report.release(.fitting)
    #expect(report.next(large) == nil)
  }

  @Test("a visit beginning while the window enters full screen tells nothing until it lands")
  func visitWhileEntering() {
    var report = ViewportReport()
    _ = report.next(small)
    report.hold(.fullScreen)
    report.newVisit()
    #expect(report.next(large) == nil)
    report.release(.fullScreen)
    #expect(report.next(large) == large)
  }

  @Test("an empty viewport is never told")
  func empty() {
    var report = ViewportReport()
    #expect(report.next(Viewport(display: 1, width: 0, height: 1000)) == nil)
  }
}
