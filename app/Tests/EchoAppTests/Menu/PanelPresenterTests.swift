import EchoHost
import EchoLink
import EchoUI
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct PanelPresenterTests {

  private func panel(
    macs: [ListedMac] = [],
    host: HostState = HostState(),
    connection: Connection = .idle,
    looking: Bool = false
  ) -> PanelState {
    PanelPresenter.state(
      sharing: true,
      host: host,
      since: nil,
      macs: macs,
      connection: connection,
      problem: nil,
      looking: looking,
      now: .now
    )
  }

  private func listed(
    _ name: String,
    at address: String,
    online: Bool? = true,
    sharing: Bool? = true,
    otherKey: Bool = false
  ) -> ListedMac {
    ListedMac(id: address, name: name, address: address, online: online, sharing: sharing, otherKey: otherKey)
  }

  @Test("an empty list says Looking while a look is under way, and that none was found once it ends")
  func emptyWhileLooking() {
    #expect(panel(looking: true).empty == MenuWords.looking)
    #expect(panel(looking: false).empty == MenuWords.noMacs)
  }

  @Test("the Mac being opened shows Connecting with a spinner until its picture shows")
  func opening() {
    let mac = listed("work", at: "work.ts.net")
    #expect(panel(macs: [mac], connection: .opening("work.ts.net")).macs.first?.reach == .opening)
    #expect(panel(macs: [mac], connection: .idle).macs.first?.reach == .open)
  }

  @Test("a Mac offline is dimmed and can't be opened; one not sharing can't be opened; one not yet asked can")
  func reach() {
    let rows = panel(macs: [
      listed("air", at: "air", online: false, sharing: nil),
      listed("studio", at: "studio", sharing: false),
      listed("mini", at: "mini"),
      listed("new", at: "new", sharing: nil),
    ])
    .macs
    #expect(rows.map(\.detail) == [MenuWords.offline, MenuWords.notSharing, MenuWords.sharing, MenuWords.looking])
    #expect(rows.map(\.reach) == [.closed, .closed, .open, .open])
    #expect(rows.map(\.isDimmed) == [true, false, false, false])
  }

  @Test("a paired Mac that answered with another key says so and can be opened, which explains")
  func otherKey() {
    let row = panel(macs: [listed("work", at: "work.ts.net", otherKey: true)]).macs.first
    #expect(row?.detail == MenuWords.otherKey)
    #expect(row?.reach == .open)
    #expect(row?.isSharing == false)
  }

  @Test("the Mac using this one comes first, saying whether it watches or controls, since when, and Stop")
  func person() {
    let since = Date(timeIntervalSinceReferenceDate: 0)
    let time = since.formatted(date: .omitted, time: .shortened)
    var host = HostState()
    host.viewer = "work"
    host.viewerMayControl = false
    let watching = PanelPresenter.state(
      sharing: true,
      host: host,
      since: since,
      macs: [],
      connection: .idle,
      problem: nil,
      now: .now
    )
    #expect(watching.person?.name == "work")
    #expect(watching.person?.stop == MenuWords.stop)
    #expect(watching.person?.detail == MenuWords.watching(since: time))
    host.viewerMayControl = true
    let controlling = PanelPresenter.state(
      sharing: true,
      host: host,
      since: since,
      macs: [],
      connection: .idle,
      problem: nil,
      now: .now
    )
    #expect(controlling.person?.detail == MenuWords.controlling(since: time))
  }

  @Test("a Mac's icon comes from the whole words of its name: an iMac, a Studio, a mini, else a laptop")
  func symbols() {
    let macs = [
      listed("Maya's iMac", at: "maya.ts.net"),
      listed("Mac Studio", at: "studio.ts.net"),
      listed("Office Mac mini", at: "office.ts.net"),
      listed("Dominik's MacBook", at: "dominik.ts.net"),
    ]
    let symbols = panel(macs: macs).macs
      .map(\.symbol)
    #expect(symbols == ["display", "macstudio", "macmini", "laptopcomputer"])
  }

  @Test("the glyph is in use while a Mac is on this one, breathing while one asks or opens, else sharing or idle")
  func glyph() {
    var host = HostState()
    #expect(PanelPresenter.glyph(sharing: false, host: host, connection: .idle) == .idle)
    #expect(PanelPresenter.glyph(sharing: true, host: host, connection: .idle) == .sharing)
    #expect(PanelPresenter.glyph(sharing: true, host: host, connection: .opening("a")) == .connecting)
    host.request = PairingRequest(name: "work", code: SampleCode.code)
    #expect(PanelPresenter.glyph(sharing: true, host: host, connection: .idle) == .connecting)
    host.viewer = "work"
    #expect(PanelPresenter.glyph(sharing: true, host: host, connection: .idle) == .inUse)
  }

  @Test("what went wrong shows in the panel")
  func problem() {
    let state = PanelPresenter.state(
      sharing: false,
      host: HostState(),
      since: nil,
      macs: [],
      connection: .idle,
      problem: "Couldn't share",
      now: .now
    )
    #expect(state.problem == "Couldn't share")
  }
}
