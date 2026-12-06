import EchoHost
import EchoLink
import EchoUI
import EchoViewer
import EchoWire
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct MainPresenterTests {
  private func listed(
    _ name: String,
    at address: String? = nil,
    online: Bool? = true,
    sharing: Bool? = true,
    otherKey: Bool = false,
    key: KeyHash? = nil
  ) -> ListedMac {
    let address = address ?? name
    return ListedMac(
      id: address,
      name: name,
      address: address,
      online: online,
      sharing: sharing,
      otherKey: otherKey,
      pairedKey: key
    )
  }

  private func page(_ shown: MainState) -> MacPageState? {
    guard case .mac(let page) = shown.stage else {
      return nil
    }
    return page
  }

  private func state(
    macs: [ListedMac] = [],
    unpaired: Set<String> = [],
    routes: [String: MacRoute] = [:],
    sharing: Bool = true,
    host: HostState = HostState(),
    permissions: [Permission: Bool] = [.screenRecording: true, .accessibility: true],
    looking: Bool = false,
    opening: String? = nil,
    visiting: String? = nil,
    visit: VisitShown? = nil,
    looks: MacLooks = MacLooks(),
    session: MainSession = MainSession(sidebar: SidebarFit(hidden: false))
  ) -> MainState {
    let panel = PanelPresenter.state(
      sharing: sharing,
      host: host,
      since: nil,
      macs: macs,
      connection: opening.map(Connection.opening) ?? .idle,
      problem: nil,
      looking: looking,
      visiting: visiting,
      looks: looks,
      now: .now
    )
    return MainPresenter.state(
      panel: panel,
      macs: macs,
      facts: PageFacts(unpaired: unpaired, routes: routes),
      name: looks.thisMac.shownName(own: "MacBook Pro"),
      icon: looks.thisMac.shownIcon(own: "MacBook Pro"),
      looks: looks,
      canLook: true,
      looking: looking,
      permissions: permissions,
      opening: opening,
      visiting: visiting,
      visit: visit,
      session: session
    )
  }

  private func chrome(_ phase: ViewerPhase, mode: ViewerMode = .watching) -> ViewerChromeState {
    ViewerPresenter.chrome(
      macs: .plain("isswork", thisMac: "MacBook Pro"),
      phase: phase,
      mode: mode,
      scale: .fit,
      showsStats: false,
      connectingShown: true,
      reconnectingShown: false,
      stillWaiting: false,
      passingNote: nil,
      pairAgainFailed: nil,
      shortcut: .standard
    )
  }

  private func picture() -> Watching {
    var watching = Watching(name: "isswork")
    watching.display = DisplayInfo(
      id: 1,
      name: "D",
      pixelWidth: 3024,
      pixelHeight: 1964,
      pointWidth: 1512,
      pointHeight: 982
    )
    watching.pictureShown = true
    return watching
  }

  private func shown(_ phase: ViewerPhase? = nil, onStage: Bool, connectingShown: Bool = true) -> VisitShown {
    var chrome = chrome(phase ?? .connected(picture()))
    if !connectingShown, case .connecting = phase {
      chrome.message = nil
    }
    var ended = false
    if case .ended = phase {
      ended = true
    }
    return VisitShown(
      address: "isswork",
      choiceID: "isswork",
      serial: 1,
      chrome: chrome,
      letIn: phase == nil || ended,
      ended: ended,
      onStage: onStage,
      pulse: 0
    )
  }

  @Test("the picture's room stays the same as the sidebar shows over the card, so the picture never restarts")
  func pictureRoom() {
    var session = MainSession(sidebar: SidebarFit(hidden: false))
    session.size = CGSize(width: 1120, height: 728)
    let beside = state(session: session)
    session.sidebar = SidebarFit(hidden: false, hasRoom: false, overlay: true)
    #expect(state(session: session).pictureRoom == beside.pictureRoom)
  }

  @Test("in full screen the full-screen button says it leaves full screen, with the symbol that does")
  func fullScreen() {
    var session = MainSession(sidebar: SidebarFit(hidden: false))
    let windowed = state(macs: [listed("isswork")], visiting: "isswork", visit: shown(onStage: true), session: session)
    _ = session.fullScreen.enter(from: .zero, within: nil, screen: 1, barStays: false)
    session.fullScreen.land(isFullScreen: true, band: .zero)
    let full = state(macs: [listed("isswork")], visiting: "isswork", visit: shown(onStage: true), session: session)
    #expect(windowed.header.controls?.fullScreen == ViewerWords.fullScreen)
    #expect(full.header.controls?.fullScreen == ViewerWords.exitFullScreen)
    #expect(full.header.controls?.fullScreenSymbol != windowed.header.controls?.fullScreenSymbol)
  }

  @Test("the first Mac is chosen until the person chooses another, and again once theirs is gone")
  func selection() {
    let macs = [listed("isswork"), listed("Studio")]
    #expect(MainPresenter.selection(nil, in: macs) == .mac("isswork"))
    #expect(MainPresenter.selection(.mac(choiceID: "Studio"), in: macs) == .mac("Studio"))
    #expect(MainPresenter.selection(.mac(choiceID: "gone"), in: macs) == .mac("isswork"))
    #expect(MainPresenter.selection(.add, in: macs) == .add)
    #expect(MainPresenter.selection(nil, in: []) == nil)
  }

  @Test("a paired Mac chosen stays chosen when a look finds it at another address")
  func stableChoice() {
    let key = KeyHash(bytes: Data(repeating: 7, count: 32))
    let before = listed("Studio", at: "studio.ts.net", key: key)
    let after = listed("Studio", at: "Studio.local", key: key)
    let choice = Chosen.mac(choiceID: before.choiceID)
    #expect(MainPresenter.selection(choice, in: [listed("isswork"), after]) == .mac("Studio.local"))
  }

  @Test("the Mac being opened keeps its page, with Open greyed out until connecting shows")
  func opening() {
    let shown = state(macs: [listed("isswork")], opening: "isswork")
    #expect(page(shown)?.canOpen == false)
    #expect(shown.header.status == MenuWords.connecting)
  }

  @Test("the Mac open here says Show, and its header says it is open here")
  func visiting() {
    let shown = state(macs: [listed("isswork")], visiting: "isswork")
    #expect(page(shown)?.open == MainWords.show("isswork"))
    #expect(page(shown)?.canOpen == true)
    #expect(shown.header.status == MenuWords.openHere)
    #expect(shown.header.dot == .acting)
  }

  @Test("while another Mac is open here, a Mac's page says Switch, as its row does")
  func switching() {
    let shown = state(macs: [listed("isswork"), listed("Studio")], visiting: "Studio")
    #expect(page(shown)?.open == MenuWords.switchTo)
    #expect(shown.sidebar.macs.first?.open == MenuWords.switchTo)
  }

  @Test("a Mac not sharing can't be opened and says how to open it")
  func notSharing() {
    let shown = page(state(macs: [listed("work", sharing: false)]))
    #expect(shown?.canOpen == false)
    #expect(shown?.open == MainWords.notSharingButton)
    #expect(shown?.note == MenuWords.turnOnSharing("work"))
  }

  @Test("a Mac answering with another key takes care, and Check… explains")
  func otherKey() {
    let shown = page(state(macs: [listed("work", otherKey: true)]))
    #expect(shown?.badge?.tone == .waiting)
    #expect(shown?.open == MenuWords.check)
    #expect(shown?.canOpen == true)
  }

  @Test("an offline Mac's page can't be opened and says how to reach it")
  func offline() {
    guard case .mac(let page) = state(macs: [listed("Air", online: false, sharing: nil)]).stage else {
      Issue.record("no Mac's page")
      return
    }
    #expect(!page.canOpen)
    #expect(page.isDimmed)
    #expect(page.open == MainWords.offlineButton)
    #expect(page.note == MainWords.wakeIt)
  }

  @Test("a Mac not yet paired says opening it asks")
  func notPaired() {
    let shown = state(macs: [listed("isswork")], unpaired: ["isswork"])
    guard case .mac(let page) = shown.stage else {
      Issue.record("no Mac's page")
      return
    }
    #expect(page.canOpen)
    #expect(page.badge?.tone == .ready)
    #expect(page.note == MainWords.asksToAllow("isswork"))
    #expect(shown.header.name == "isswork")
    #expect(shown.header.dot == .live)
  }

  @Test("with no Macs the card says what to do on the other Mac, and Look Again waits while a look runs")
  func noMacs() {
    let whileLooking = state(looking: true)
    if case .empty(let looking) = whileLooking.stage {
      #expect(looking.lookAgain == nil)
    } else {
      Issue.record("no empty page while looking")
    }
    let empty = state()
    guard case .empty(let page) = empty.stage else {
      Issue.record("no empty page")
      return
    }
    #expect(page.title == MenuWords.noMacsTitle)
    #expect(page.detail == MainWords.noMacsDetail)
    #expect(page.lookAgain == MainWords.lookAgain)
    #expect(empty.sidebar.selected == nil)
  }

  @Test("someone using this Mac shows under it with Stop")
  func person() {
    var host = HostState()
    host.viewer = "isswork"
    host.viewerMayControl = true
    let person = state(host: host).sidebar.thisMac.person
    #expect(person?.name == "isswork")
    #expect(person?.stop == MenuWords.stop)
  }

  @Test("this Mac says what it needs while Screen Recording is off, and only while it is shared")
  func needsScreenRecording() {
    let off: [Permission: Bool] = [.screenRecording: false, .accessibility: true]
    let shared = state(permissions: off).sidebar.thisMac
    #expect(shared.line == MainWords.needsScreenRecording)
    #expect(shared.needsFix)
    let notShared = state(sharing: false, permissions: off).sidebar.thisMac
    #expect(notShared.line == MainWords.thisMacNotShared)
    #expect(!notShared.needsFix)
  }

  @Test("the sidebar is away from a visit's first picture until the visit ends, and the card is dark only meanwhile")
  func onStage() {
    let macs = [listed("isswork"), listed("Studio")]
    let connecting = state(macs: macs, visiting: "isswork", visit: shown(.connecting, onStage: false))
    #expect(connecting.sidebar.mode == .shown)
    #expect(!connecting.isOnStage)
    if case .connecting = connecting.stage {
    } else {
      Issue.record("connecting doesn't show its page")
    }
    let picture = state(macs: macs, visiting: "isswork", visit: shown(onStage: true))
    #expect(picture.sidebar.mode == .hidden)
    #expect(picture.isOnStage)
    #expect(picture.stage == .picture)
    #expect(picture.header.leave == ViewerWords.disconnect)
    #expect(picture.header.controls != nil)
    let ended = state(macs: macs, visit: shown(.ended(.stopped), onStage: false))
    #expect(ended.sidebar.mode == .shown)
    #expect(!ended.isOnStage)
  }

  @Test("a locked Mac keeps the sidebar away and the card dark, and keeps its Mac chosen")
  func locked() {
    var watching = picture()
    watching.locked = true
    var session = MainSession(sidebar: SidebarFit(hidden: false))
    session.chosen = .mac(choiceID: "Studio")
    let shown = state(
      macs: [listed("isswork"), listed("Studio")],
      visiting: "isswork",
      visit: shown(.connected(watching), onStage: true),
      session: session
    )
    #expect(shown.sidebar.mode == .hidden)
    #expect(shown.isOnStage)
    #expect(shown.sidebar.selected == .mac("isswork"))
    if case .message = shown.stage {
    } else {
      Issue.record("a locked Mac shows no message")
    }
  }

  @Test("the Mac open here says what the header says, with the blue dot")
  func openHere() {
    let visit = shown(onStage: true)
    let shown = state(macs: [listed("isswork")], visiting: "isswork", visit: visit)
    #expect(shown.sidebar.macs.first?.detail == shown.header.status)
    #expect(shown.sidebar.macs.first?.dot == .open)
  }

  @Test("a Mac found on the tailnet says so, and one on this network says that")
  func routes() {
    let macs = [listed("work", at: "work.ts.net"), listed("studio", at: "Studio.local")]
    let routes: [String: MacRoute] = ["work.ts.net": .tailnet, "Studio.local": .network]
    var session = MainSession(sidebar: SidebarFit(hidden: false))
    #expect(page(state(macs: macs, routes: routes, session: session))?.line == MainWords.reachedOverTailscale)
    session.chosen = .mac(choiceID: "Studio.local")
    #expect(page(state(macs: macs, routes: routes, session: session))?.line == MainWords.onThisNetwork)
  }

  @Test("the page stays up, being opened, until connecting has lasted long enough to show")
  func quickConnect() {
    let visit = shown(.connecting, onStage: false, connectingShown: false)
    let quick = state(macs: [listed("isswork")], visiting: "isswork", visit: visit)
    #expect(page(quick)?.canOpen == false)
    #expect(quick.header.status == quick.sidebar.macs.first?.detail)
  }

  @Test("another Mac picked while this one is on the card is asked about, and nothing is asked once it ended")
  func prompt() {
    var session = MainSession(sidebar: SidebarFit(hidden: false))
    session.switching = SwitchAsk(choiceID: "Studio", visit: 1)
    let macs = [listed("isswork"), listed("Studio")]
    let asked = state(macs: macs, visiting: "isswork", visit: shown(onStage: true), session: session)
    #expect(asked.prompt?.title == MainWords.leave("isswork", for: "Studio"))
    let ended = state(macs: macs, visit: shown(.ended(.stopped), onStage: false), session: session)
    #expect(ended.prompt == nil)
  }

  @Test("a Mac's page, its header and its Open button, and the switch prompt, use the name chosen for it")
  func chosenName() {
    var looks = MacLooks()
    looks.keep(MacLook(name: "Desk"), for: "Studio")
    var session = MainSession(sidebar: SidebarFit(hidden: false))
    session.chosen = .mac(choiceID: "Studio")
    let page = state(macs: [listed("isswork"), listed("Studio")], looks: looks, session: session)
    #expect(page.header.name == "Desk")
    guard case .mac(let macPage) = page.stage else {
      Issue.record("no Mac's page")
      return
    }
    #expect(macPage.name == "Desk")
    #expect(macPage.open == MainWords.open("Desk"))
    session.switching = SwitchAsk(choiceID: "Studio", visit: 1)
    let macs = [listed("isswork"), listed("Studio")]
    let asked = state(macs: macs, visiting: "isswork", visit: shown(onStage: true), looks: looks, session: session)
    #expect(asked.prompt?.title == MainWords.leave("isswork", for: "Desk"))
  }

  @Test("this Mac's row shows the name and icon chosen for it")
  func thisMacLook() {
    var looks = MacLooks()
    looks.thisMac = MacLook(name: "Desk", icon: .iMac)
    let thisMac = state(looks: looks).sidebar.thisMac
    #expect(thisMac.name == "Desk")
    #expect(thisMac.symbol == MacIcon.iMac.symbol)
  }

  @Test("a question never answered stays with its visit and never comes back over a later one")
  func promptOfItsVisit() {
    var session = MainSession(sidebar: SidebarFit(hidden: false))
    session.switching = SwitchAsk(choiceID: "Studio", visit: 0)
    let macs = [listed("isswork"), listed("Studio")]
    #expect(state(macs: macs, visiting: "isswork", visit: shown(onStage: true), session: session).prompt == nil)
  }

  @Test("the Mac open here keeps its row, its page and its dot when a look finds it at another address")
  func visitMoved() throws {
    let key = KeyHash(bytes: Data(repeating: 7, count: 32))
    let moved = listed("isswork", at: "isswork.local", key: key)
    let before = shown(onStage: true)
    let visit = VisitShown(
      address: "isswork.ts.net",
      choiceID: moved.choiceID,
      serial: before.serial,
      chrome: before.chrome,
      letIn: true,
      ended: false,
      onStage: true,
      pulse: 0
    )
    let shown = state(macs: [listed("Studio"), moved], visiting: "isswork.ts.net", visit: visit)
    #expect(shown.sidebar.selected == .mac("isswork.local"))
    #expect(shown.sidebar.macs.last?.dot == .open)
    #expect(shown.stage == .picture)
  }

  @Test("the control shortcut is hinted while the picture has the card of a Mac that lets this one control it")
  func hint() {
    var controlled = picture()
    controlled.control = .allowed
    let visit = shown(.connected(controlled), onStage: true)
    let hint = state(macs: [listed("isswork")], visiting: "isswork", visit: visit).hint
    #expect(hint?.words == MainWords.takesControl)
    #expect(hint?.keys == visit.chrome.controlNote.keys)
    let connecting = shown(.connecting, onStage: false)
    #expect(state(macs: [listed("isswork")], visiting: "isswork", visit: connecting).hint == nil)
  }
}
