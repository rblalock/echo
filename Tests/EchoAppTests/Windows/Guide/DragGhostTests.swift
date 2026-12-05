import CoreGraphics
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct DragGhostTests {
  private func near(_ point: CGPoint, _ x: CGFloat, _ y: CGFloat) -> Bool {
    abs(point.x - x) < 0.001 && abs(point.y - y) < 0.001
  }

  @Test("the ghost flies from the icon's middle into the upper list, past the sidebar, in the overlay's points")
  func path() {
    let settings = CGRect(x: 100, y: 100, width: 600, height: 500)
    let card = CGRect(x: 716, y: 300, width: 300, height: 300)
    let icon = CGRect(x: 816, y: 400, width: 64, height: 64)
    let start = Date(timeIntervalSinceReferenceDate: 0)
    let (area, path) = DragGhost.path(icon: icon, settings: settings, card: card, start: start)
    #expect(area == CGRect(x: 20, y: 20, width: 1076, height: 660))
    #expect(near(path.from, 828, 248))
    #expect(near(path.to, 452, 270))
  }
}
