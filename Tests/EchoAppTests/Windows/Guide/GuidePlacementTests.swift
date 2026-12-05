import CoreGraphics
import Testing

@testable import EchoApp

@MainActor
struct GuidePlacementTests {
  private let card = CGSize(width: 300, height: 400)
  private let visible = CGRect(x: 0, y: 0, width: 1800, height: 1100)

  @Test("the guide sits right of System Settings, tops aligned")
  func right() {
    let settings = CGRect(x: 200, y: 300, width: 700, height: 600)
    let origin = GuidePlacement.beside(card: card, settings: settings, visible: visible)
    #expect(origin == CGPoint(x: settings.maxX + GuidePlacement.gap, y: settings.maxY - card.height))
  }

  @Test("with no room right it sits left, and with neither at the screen's left edge")
  func leftOrEdge() {
    let wide = CGRect(x: 1000, y: 300, width: 700, height: 600)
    let left = GuidePlacement.beside(card: card, settings: wide, visible: visible)
    #expect(left.x == wide.minX - GuidePlacement.gap - card.width)
    let full = CGRect(x: 100, y: 300, width: 1600, height: 600)
    let edge = GuidePlacement.beside(card: card, settings: full, visible: visible)
    #expect(edge.x == visible.minX + GuidePlacement.sideGap)
  }

  @Test("it stays within the screen")
  func within() {
    let short = CGRect(x: 200, y: 0, width: 700, height: 200)
    let origin = GuidePlacement.beside(card: card, settings: short, visible: visible)
    #expect(origin.y == visible.minY)
    let aside = GuidePlacement.aside(card: card, visible: visible)
    #expect(aside == CGPoint(x: GuidePlacement.sideGap, y: visible.midY - card.height / 2))
  }

  @Test("small moves jump, large ones glide, tiny ones stay")
  func moves() {
    let here = CGPoint(x: 100, y: 100)
    #expect(GuidePlacement.move(from: here, to: CGPoint(x: 100.5, y: 100)) == .stay)
    #expect(GuidePlacement.move(from: here, to: CGPoint(x: 110, y: 110)) == .jump)
    #expect(GuidePlacement.move(from: here, to: CGPoint(x: 200, y: 100)) == .glide)
  }
}
