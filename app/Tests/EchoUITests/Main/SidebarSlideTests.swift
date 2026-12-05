import CoreGraphics
import Testing

@testable import EchoUI

struct SidebarSlideTests {
  @Test("a line of words holds back the room it would lose until the sidebar has come to rest")
  func wordsHold() {
    let leading: (SidebarMode) -> CGFloat = {
      MainLayout.headerLeading(mode: $0, buttons: MainLayout.windowButtons, stageTakesScreen: false)
    }
    // Showing: the card narrows at once, so the words already take the narrow room while the edge travels.
    let showing = SidebarSlide(drawn: .hidden, settling: .shown, rested: .hidden)
    let narrow = MainLayout.sidebarRoom(.shown) + MainLayout.headerInset
    let wide =
      MainLayout.cardLeading(.hidden)
      + MainLayout.headerLeading(mode: .hidden, buttons: MainLayout.windowButtons, stageTakesScreen: false)
    #expect(showing.wordsHold(leading: leading) == narrow - wide)
    // Hiding: the words keep the narrow room until the slide has settled.
    let hiding = SidebarSlide(drawn: .hidden, settling: .hidden, rested: .shown)
    #expect(hiding.wordsHold(leading: leading) == narrow - wide)
    let hidden = SidebarSlide(.hidden)
    let shown = SidebarSlide(.shown)
    #expect(hidden.wordsHold(leading: leading) == 0)
    #expect(shown.wordsHold(leading: leading) == 0)
  }
}
