import CoreGraphics
import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct TransferChipPlaceTests {
  private let inset = ViewerLayout.transferBottom
  // A picture at Fit, centred in its room with bars at its sides.
  private let picture = CGRect(x: 210, y: 0, width: 664, height: 664)

  @Test("the transfer card stands in the picture's bottom-trailing corner, the inset in from both edges")
  func corner() {
    let frame = TransferChipPlace.frame(size: CGSize(width: 240.4, height: 47.6), in: picture)
    #expect(frame == CGRect(x: picture.maxX - inset - 241, y: picture.minY + inset, width: 241, height: 48))
  }

  @Test("a transfer card's words wrap at its widest, however wide the picture")
  func widest() {
    #expect(TransferChipPlace.room(in: picture).width == ViewerLayout.transferWidth)
  }

  @Test("a transfer card asking for more than the picture leaves it stays inside the picture's insets")
  func kept() {
    let small = CGRect(x: 40, y: 20, width: 120, height: 60)
    let frame = TransferChipPlace.frame(size: CGSize(width: 300, height: 78), in: small)
    #expect(small.insetBy(dx: inset, dy: inset) == frame)
  }
}
