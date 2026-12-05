import AppKit
import EchoHost
import EchoWire
import Testing

@testable import EchoApp
@testable import EchoLink

@MainActor
struct PicturePaneTests {
  private let pasteboard = NSPasteboard(name: NSPasteboard.Name("dev.theiskaa.echo.tests.\(UUID())"))
  private let wide = DisplayInfo(
    id: 1,
    name: "W",
    pixelWidth: 3456,
    pixelHeight: 2234,
    pointWidth: 1728,
    pointHeight: 1117
  )
  private let display = DisplayInfo(
    id: 1,
    name: "D",
    pixelWidth: 3024,
    pixelHeight: 1964,
    pointWidth: 1512,
    pointHeight: 982
  )

  private func pane(_ told: @escaping (Viewport) -> Void = { _ in }) throws -> PicturePane {
    let suite = "echo-tests-pane"
    let defaults = try #require(UserDefaults(suiteName: suite))
    let pane = PicturePane(preferences: Preferences(defaults), leftOut: HiddenWindows())
    var events = PaneEvents.none
    events.resized = told
    pane.events = events
    pane.frame = NSRect(x: 0, y: 0, width: 1084, height: 664)
    return pane
  }

  private func input() -> ViewerInput {
    ViewerInput(clipboard: Clipboard(pasteboard) { .ask }) { _ in }
  }

  @Test("a visit shows the pane, and its end hides it and forgets the display")
  func lifecycle() throws {
    let pane = try pane()
    #expect(pane.isHidden)
    pane.begin(input())
    #expect(!pane.isHidden)
    pane.show(display: display)
    #expect(pane.display == display)
    pane.end()
    #expect(pane.isHidden)
    #expect(pane.display == nil)
  }

  @Test("the next visit tells its viewport afresh, though it is the same as the last visit's")
  func nextVisit() throws {
    var told: [Viewport] = []
    let pane = try pane { told.append($0) }
    pane.begin(input())
    pane.show(display: display)
    pane.end()
    pane.begin(input())
    pane.show(display: display)
    #expect(told.count == 2)
    #expect(told.first == told.last)
  }

  @Test("the viewport told ahead for a room is the one the pane tells once it has that room, so it is told once")
  func toldAhead() throws {
    var told: [Viewport] = []
    let pane = try pane { told.append($0) }
    pane.begin(input())
    pane.show(display: wide)
    pane.holdReports(.fullScreen)
    let room = NSRect(x: 0, y: 0, width: 1512, height: 950)
    pane.tellAhead(room: room.size)
    pane.frame = room
    pane.layoutSubtreeIfNeeded()
    pane.releaseReports(.fullScreen)
    // Fit for 3456 × 2234 in 1512 × 950 points is 1470 × 950, in this screen's pixels: 2940 × 1900 at 2×.
    let scale = pane.convertToBacking(NSRect(x: 0, y: 0, width: 1, height: 1)).width
    #expect(told.count == 2)
    #expect(told.last == Viewport(display: 1, width: UInt32(1470 * scale), height: UInt32(950 * scale)))
  }

  @Test("at 100% entering and leaving full screen tell nothing, as the viewport is the display's own pixels")
  func actualTellsNothing() throws {
    var told: [Viewport] = []
    let pane = try pane { told.append($0) }
    pane.begin(input())
    pane.show(display: display)
    pane.show(scale: .actual)
    let before = told.count
    for room in [NSRect(x: 0, y: 0, width: 1512, height: 950), NSRect(x: 0, y: 0, width: 1084, height: 664)] {
      pane.holdReports(.fullScreen)
      pane.tellAhead(room: room.size)
      pane.frame = room
      pane.layoutSubtreeIfNeeded()
      pane.releaseReports(.fullScreen)
    }
    #expect(told.count == before)
  }
}
