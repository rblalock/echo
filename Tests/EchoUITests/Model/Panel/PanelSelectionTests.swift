import EchoUI
import Testing

struct PanelSelectionTests {
  private func mac(_ id: String, _ reach: PanelMac.Reach) -> PanelMac {
    PanelMac(id: id, name: id, detail: "", symbol: "", dot: nil, hint: nil, isDimmed: false, reach: reach, open: "")
  }

  @Test("the keyboard lands on Macs that can be opened, then the menu commands, one at a time, wrapping round")
  func rows() {
    let rows = PanelSelection.rows([mac("a", .open), mac("b", .closed), mac("c", .opening), mac("d", .open)])
    #expect(rows == [.mac("a"), .mac("d"), .settings, .checkUpdates, .quit])
    #expect(PanelSelection.next(after: nil, step: 1, in: rows) == .mac("a"))
    #expect(PanelSelection.next(after: .mac("d"), step: 1, in: rows) == .settings)
    #expect(PanelSelection.next(after: .quit, step: 1, in: rows) == .mac("a"))
    #expect(PanelSelection.next(after: nil, step: -1, in: rows) == .quit)
    #expect(PanelSelection.next(after: nil, step: 1, in: []) == nil)
  }

  @Test(
    "Return opens the lit Mac, Settings or Quit; a Mac named like a menu item is still a Mac; one closed does nothing"
  )
  func returnKey() {
    let macs = [mac("quit", .open), mac("b", .closed)]
    #expect(PanelSelection.event(for: .mac("quit"), in: macs) == .open(id: "quit"))
    #expect(PanelSelection.event(for: .quit, in: macs) == .quit)
    #expect(PanelSelection.event(for: .checkUpdates, in: macs) == .checkUpdates)
    #expect(PanelSelection.event(for: .settings, in: macs) == .settings)
    #expect(PanelSelection.event(for: .mac("b"), in: macs) == nil)
    #expect(PanelSelection.event(for: nil, in: macs) == nil)
  }
}
