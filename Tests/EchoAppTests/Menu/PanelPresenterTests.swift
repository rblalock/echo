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
    problem: Problem? = nil,
    looking: Bool = false,
    visiting: String? = nil
  ) -> PanelState {
    PanelPresenter.state(
      sharing: true,
      host: host,
      since: nil,
      macs: macs,
      connection: connection,
      problem: problem,
      looking: looking,
      visiting: visiting,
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

  @Test("an empty list says Looking while a look is under way, and what to do once it ends")
  func emptyWhileLooking() {
    let looking = panel(looking: true)
    #expect(looking.isLooking)
    #expect(!looking.isEmpty)
    let ended = panel(looking: false)
    #expect(!ended.isLooking)
    #expect(ended.isEmpty)
    #expect(ended.emptyTitle == MenuWords.noMacsTitle)
    #expect(ended.openSetup == MenuWords.openSetup)
    let found = panel(macs: [listed("work", at: "work.ts.net", sharing: nil)], looking: true)
    #expect(!found.isLooking)
    #expect(!found.isEmpty)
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
    #expect(rows.map(\.dot) == [nil, nil, .live, nil])
  }

  @Test("a Mac not sharing or offline says on hover what would open it, and still can't be opened")
  func hints() {
    let rows = panel(macs: [
      listed("air", at: "air", online: false, sharing: nil),
      listed("Studio", at: "studio", sharing: false),
      listed("mini", at: "mini"),
    ])
    .macs
    let hints = [MenuWords.offlineHint, MenuWords.turnOnSharing("Studio"), MenuWords.sharing]
    #expect(rows.map { $0.detail(hovering: true) } == hints)
    #expect(rows.map { $0.detail(hovering: false) } == [MenuWords.offline, MenuWords.notSharing, MenuWords.sharing])
    #expect(rows.map(\.canOpen) == [false, false, true])
  }

  @Test("a Mac with another key shows a caution and Check…")
  func otherKey() {
    let row = panel(macs: [listed("work", at: "work.ts.net", otherKey: true)]).macs.first
    #expect(row?.detail == MenuWords.otherKey)
    #expect(row?.dot == .caution)
    #expect(row?.open == MenuWords.check)
    #expect(row?.reach == .open)
  }

  @Test("while a Mac is open its row says it is open here, and every other open row says Switch")
  func visiting() {
    let macs = [listed("Studio", at: "studio"), listed("mini", at: "mini"), listed("new", at: "new", sharing: nil)]
    let rows = panel(macs: macs, visiting: "studio").macs
    #expect(rows.map(\.detail) == [MenuWords.openHere, MenuWords.sharing, MenuWords.looking])
    #expect(rows.map(\.dot) == [.open, .live, nil])
    #expect(rows.map(\.open) == [MenuWords.show, MenuWords.switchTo, MenuWords.switchTo])
    #expect(rows.map(\.reach) == [.open, .open, .open])
    let alone = panel(macs: macs).macs
    #expect(alone.map(\.open) == [MenuWords.open, MenuWords.open, MenuWords.open])
    let connecting = panel(macs: macs, connection: .opening("studio"), visiting: "studio").macs.first
    #expect(connecting?.reach == .opening)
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

  @Test("a Mac's row shows the name and icon chosen for it, and says what to turn on by that name")
  func chosenLook() {
    var looks = MacLooks()
    let mac = listed("isswork", at: "isswork.local", sharing: false)
    looks.keep(MacLook(name: "Desk", icon: .iMac), for: mac.choiceID)
    let row = PanelPresenter.state(
      sharing: true,
      host: HostState(),
      since: nil,
      macs: [mac],
      connection: .idle,
      problem: nil,
      looks: looks,
      now: .now
    )
    .macs[0]
    #expect(row.name == "Desk")
    #expect(row.symbol == MacIcon.iMac.symbol)
    #expect(row.hint == MenuWords.turnOnSharing("Desk"))
  }

  @Test("the Mac using this one is named and drawn as chosen for its key")
  func personLook() {
    let key = KeyHash(bytes: Data("work".utf8))
    var looks = MacLooks()
    looks.keep(MacLook(name: "Desk", icon: .macMini), for: ListedMac.choiceID(key: key))
    var host = HostState()
    host.viewer = "work"
    host.viewerKey = key
    let person = PanelPresenter.state(
      sharing: true,
      host: host,
      since: nil,
      macs: [],
      connection: .idle,
      problem: nil,
      looks: looks,
      now: .now
    )
    .person
    #expect(person?.name == "Desk")
    #expect(person?.symbol == MacIcon.macMini.symbol)
  }

  @Test("the person row carries the banner's fix line")
  func personFix() {
    let since = Date(timeIntervalSinceReferenceDate: 0)
    let time = since.formatted(date: .omitted, time: .shortened)
    var host = HostState()
    host.viewer = "work"
    host.viewerMayControl = true
    func person() -> PanelPerson? {
      let panel = PanelPresenter.state(
        sharing: true,
        host: host,
        since: since,
        macs: [],
        connection: .idle,
        problem: nil,
        now: .now
      )
      return panel.person
    }
    #expect(person()?.fix == nil)
    host.controlBlocked = true
    #expect(person()?.detail == MenuWords.watchingOnly(since: time))
    #expect(person()?.fix == MenuWords.needsAccessibility)
    host.pictureBlocked = true
    #expect(person()?.detail == MenuWords.connected(since: time))
    #expect(person()?.fix == MenuWords.needsScreenRecording)
    // A Mac only allowed to watch misses nothing without Accessibility.
    host.pictureBlocked = false
    host.viewerMayControl = false
    #expect(person()?.detail == MenuWords.watching(since: time))
    #expect(person()?.fix == nil)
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

  @Test("sharing that couldn't start is a callout with Try Again")
  func cantListen() {
    let state = panel(problem: .link(.cantListen))
    #expect(state.callout?.title == MenuWords.sharingCouldntStart)
    #expect(state.callout?.detail == MenuWords.anotherCopy)
    #expect(state.callout?.actions == [.init(title: MenuWords.tryAgain, event: .share(true), isPrimary: true)])
    #expect(state.problemLine == nil)
  }

  @Test("the Macs to pair again, for a new key or a lost list, are a callout with why, Show Macs and Done")
  func pairAgain() {
    let reasons = [(Problem.pairAgain, MenuWords.pairAgainDetail), (.listLost, MenuWords.listLostDetail)]
    for (problem, why) in reasons {
      let state = panel(problem: problem)
      #expect(state.callout?.title == MenuWords.pairAgainTitle)
      #expect(state.callout?.detail == why)
      #expect(
        state.callout?.actions == [
          .init(title: MenuWords.showMacs, event: .showMacs), .init(title: MenuWords.done, event: .pairAgainSeen),
        ]
      )
    }
  }

  @Test("a failed reopen is a callout with Quit Echo; a key or list problem stays one line")
  func lines() {
    let reopen = panel(problem: .reopenFailed)
    #expect(reopen.callout?.title == MenuWords.couldntReopen)
    #expect(reopen.callout?.actions == [.init(title: MenuWords.quit, event: .quit)])
    for error in [LinkError.identityUnavailable, .pairedMacsUnsaved] {
      let state = panel(problem: .link(error))
      #expect(state.callout == nil)
      #expect(state.problemLine == error.description)
    }
    #expect(panel().callout == nil)
    #expect(panel().problemLine == nil)
  }
}
