import CoreGraphics
import Testing

@testable import EchoHost

struct FrontWindowTests {
  private static let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
  private static let backstop = FrontWindow(number: 1, owner: 10, layer: -2_147_483_626, bounds: screen)
  private static let desktop = FrontWindow(number: 2, owner: 11, layer: -2_147_483_603, bounds: screen)
  private static let dockOverlay = FrontWindow(number: 3, owner: 12, layer: 20, bounds: screen)
  private static let menuBar = FrontWindow(
    number: 4,
    owner: 13,
    layer: 24,
    bounds: CGRect(x: 0, y: 0, width: 1512, height: 24)
  )
  private static let app = FrontWindow(
    number: 5,
    owner: 14,
    layer: 0,
    bounds: CGRect(x: 100, y: 100, width: 400, height: 300)
  )

  @Test("a drop reaches the window that holds the point, past clear overlays the size of the screen")
  func pastOverlays() {
    let windows = [Self.menuBar, Self.dockOverlay, Self.app, Self.desktop, Self.backstop]
    #expect(FrontWindow.at(CGPoint(x: 200, y: 200), in: windows) == Self.app)
    #expect(FrontWindow.at(CGPoint(x: 900, y: 600), in: windows)?.isDesktop == true)
  }

  @Test("the pointer the window server lists at the point is passed over")
  func pastPointer() {
    let pointer = FrontWindow(
      number: 6,
      owner: 15,
      layer: FrontWindow.pointer,
      bounds: CGRect(x: 895, y: 595, width: 28, height: 40)
    )
    let windows = [pointer, Self.menuBar, Self.dockOverlay, Self.app, Self.desktop, Self.backstop]
    #expect(FrontWindow.at(CGPoint(x: 900, y: 600), in: windows)?.isDesktop == true)
  }

  @Test("the menu bar is what a drop on it reaches")
  func menuBar() {
    let windows = [Self.menuBar, Self.dockOverlay, Self.desktop, Self.backstop]
    #expect(FrontWindow.at(CGPoint(x: 300, y: 10), in: windows) == Self.menuBar)
  }
}
