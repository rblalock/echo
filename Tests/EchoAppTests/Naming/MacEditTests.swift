import EchoUI
import Testing

@testable import EchoApp

@MainActor
struct MacEditTests {
  private let other = MacEdit.Mac.other(id: "key AAAA")

  @Test("the draft keeps the name as typed, cut to fit, and Reset leaves nothing chosen")
  func draft() {
    var edit = MacEdit(other, place: .onRow, own: "isswork", look: MacLook(icon: .macMini))
    edit.change(.name(String(repeating: "a", count: 50)))
    #expect(edit.name.count == MacName.longest)
    edit.change(.icon(.iMac))
    #expect(edit.look.icon == .iMac)
    edit.change(.reset)
    #expect(edit.look == MacLook())
  }

  @Test("everything shows the draft over the looks kept, and saving keeps it by the Mac's key")
  func shownAndKept() {
    var edit = MacEdit(other, place: .onPage, own: "isswork", look: MacLook())
    edit.change(.name("Desk"))
    let shown = edit.shown(over: MacLooks())
    #expect(shown.look("key AAAA").name == "Desk")
    #expect(edit.keeping == .keepLook(MacLook(name: "Desk"), id: "key AAAA"))
  }
}
