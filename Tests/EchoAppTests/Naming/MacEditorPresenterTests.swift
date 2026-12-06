import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct MacEditorPresenterTests {
  @Test("with nothing chosen the icon the name suggests is selected, there is nothing to reset, and the field is empty")
  func nothingChosen() {
    let edit = MacEdit(.thisMac, place: .onRow, own: "Kaan's Mac Studio", look: MacLook())
    let state = MacEditorPresenter.state(edit, target: .thisMac)
    #expect(state.name.isEmpty)
    #expect(state.placeholder == "Kaan's Mac Studio")
    let selected = state.choices.filter(\.isSelected)
    #expect(selected.map(\.icon) == [.macStudio])
    #expect(!state.canReset)
    #expect(state.note == NamingWords.othersSee)
  }

  @Test("another Mac's name is only this Mac's, and anything chosen can be reset")
  func otherMac() {
    let edit = MacEdit(.other(id: "a"), place: .onRow, own: "isswork", look: MacLook(icon: .display))
    let state = MacEditorPresenter.state(edit, target: .mac("a"))
    #expect(state.note == NamingWords.onlyHere)
    #expect(state.canReset)
  }
}
