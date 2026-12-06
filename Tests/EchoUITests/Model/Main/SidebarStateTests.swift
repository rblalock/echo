import Testing

@testable import EchoUI

struct SidebarStateTests {
  @Test("while the sidebar shows over the card, only that copy carries the editor, so it never opens twice")
  func editorOverTheCard() {
    var state = PreviewStates.sidebarEditingThisMac
    #expect(state.besideCard.editor != nil)
    state.overlay = true
    #expect(state.besideCard.editor == nil)
  }
}
