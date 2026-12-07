import CoreGraphics
import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct CornerCardPlaceTests {
  private let inset = CornerCardLayout.inset
  // A picture at Fit, centred in its room with bars at its sides.
  private let picture = CGRect(x: 210, y: 0, width: 664, height: 664)

  @Test("the transfer card stands in the picture's bottom-trailing corner, the inset in from both edges")
  func corner() {
    let frame = CornerCardPlace.frame(size: CGSize(width: 240.4, height: 47.6), in: picture)
    #expect(frame == CGRect(x: picture.maxX - inset - 241, y: picture.minY + inset, width: 241, height: 48))
  }

  @Test("the update sits above a file transfer with both trailing edges aligned")
  func stacked() {
    let window = CGRect(x: 0, y: 0, width: 480, height: 300)
    let file = CGRect(x: 180, y: 25, width: 215, height: 52)
    let size = CGSize(width: 240, height: 48)
    let area = CornerCardPlace.area(in: window, above: file)
    let update = CornerCardPlace.frame(size: size, in: area)
    #expect(update.minY == file.maxY + inset)
    #expect(update.maxX == file.maxX)
    #expect(CornerCardPlace.area(in: window, above: nil) == window)
  }

  @Test("a transfer card's words wrap at its widest, however wide the picture")
  func widest() {
    #expect(CornerCardPlace.room(in: picture).width == CornerCardLayout.width)
  }

  @Test("a transfer card asking for more than the picture leaves it stays inside the picture's insets")
  func kept() {
    let small = CGRect(x: 40, y: 20, width: 120, height: 60)
    let frame = CornerCardPlace.frame(size: CGSize(width: 300, height: 78), in: small)
    #expect(small.insetBy(dx: inset, dy: inset) == frame)
  }

  @Test("the card's room stands in the area's bottom-trailing corner, so the card changes shape from there")
  func roomFrame() {
    let area = CGRect(x: 40, y: 20, width: 800, height: 500)
    let room = CornerCardPlace.roomFrame(in: area)
    #expect(room.maxX == area.maxX - inset)
    #expect(room.minY == area.minY + inset)
    #expect(room.size == CornerCardPlace.room(in: area))
  }
}
