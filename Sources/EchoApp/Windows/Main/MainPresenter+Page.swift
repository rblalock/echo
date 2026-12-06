import EchoLink
import EchoUI

extension MainPresenter {
  /// The card for the row chosen: the Mac's page with its name and state in the header; the page for adding a Mac;
  /// or, with no Mac listed, what to do on the other Mac.
  ///
  /// - Parameters:
  ///   - selected: The row chosen.
  ///   - panel: What the menu bar panel draws, whose rows have the Macs' words.
  ///   - macs: The Macs listed, as found.
  ///   - facts: What the Macs' pages say beyond their rows.
  ///   - canLook: Whether a look for the other Macs can help now: not without this Mac's key, nor while one runs.
  ///   - opening: The address of the Mac being opened, if any.
  ///   - visiting: The address of the Mac open here, if any.
  /// - Returns: The header and the stage.
  static func page(
    _ selected: SidebarItem?,
    panel: PanelState,
    macs: [ListedMac],
    facts: PageFacts,
    canLook: Bool,
    opening: String?,
    visiting: String?
  ) -> (HeaderState, StageState) {
    guard case .mac(let id) = selected,
      let mac = macs.first(where: { $0.id == id }),
      let row = panel.macs.first(where: { $0.id == id })
    else {
      let title = selected == .add ? MainWords.addMacTitle : panel.isLooking ? panel.lookingTitle : panel.emptyTitle
      let empty = EmptyPageState(
        title: title,
        detail: MainWords.noMacsDetail,
        openSetup: panel.openSetup,
        lookAgain: canLook ? MainWords.lookAgain : nil
      )
      return (HeaderState(name: "", status: "", dot: nil, controls: nil, leave: nil, pulse: 0), .empty(empty))
    }
    let header = HeaderState(
      name: row.name,
      status: row.detail,
      dot: row.dot.map(dot),
      controls: nil,
      leave: nil,
      pulse: 0
    )
    return (header, .mac(macPage(mac, row: row, facts: facts, opening: opening, visiting: visiting)))
  }

  // A Mac's page, in the order the panel's row decides its state: being opened, open here, answering with another key,
  // offline, not shared, shared, or not yet asked. Under a Mac that can be opened, how it is reached, and when it was
  // last opened, or for one never paired, that opening it asks.
  private static func macPage(
    _ mac: ListedMac,
    row: PanelMac,
    facts: PageFacts,
    opening: String?,
    visiting: String?
  ) -> MacPageState {
    let opened = facts.lastOpened[mac.choiceID] ?? facts.lastOpened[mac.id]
    let note =
      facts.unpaired.contains(mac.id)
      ? MainWords.asksToAllow(row.name) : LastOpenedWords.note(opened, now: facts.now, calendar: facts.calendar)
    let route = facts.routes[mac.id].map(Self.route)
    var page = MacPageState(
      id: mac.id,
      symbol: row.symbol,
      badge: nil,
      name: row.name,
      line: nil,
      // While another Mac is open here, opening this one leaves it, as the panel's row says.
      open: visiting == nil ? MainWords.open(row.name) : row.open,
      canOpen: row.canOpen,
      isDimmed: row.isDimmed,
      note: note,
      edit: NamingWords.editLook
    )
    let ready = ViewerBadge(symbol: ViewerFigure.ready, tone: .ready)
    let away = ViewerBadge(symbol: ViewerFigure.away, tone: .ended)
    let caution = ViewerBadge(symbol: ViewerFigure.caution, tone: .waiting)
    if opening == mac.id {
      (page.badge, page.line, page.canOpen) = (ready, route, false)
    } else if visiting == mac.id {
      (page.badge, page.line, page.open) = (ready, route, MainWords.show(row.name))
    } else if mac.otherKey {
      (page.badge, page.line, page.open, page.note) = (caution, row.detail, row.open, nil)
    } else if mac.online == false {
      (page.badge, page.line, page.open, page.note) = (away, row.detail, MainWords.offlineButton, MainWords.wakeIt)
    } else if mac.sharing == false {
      (page.badge, page.line, page.open, page.note) = (away, row.detail, MainWords.notSharingButton, row.hint)
    } else if mac.sharing == true {
      (page.badge, page.line) = (ready, route)
    } else {
      page.line = row.detail
    }
    return page
  }

  private static func route(_ route: MacRoute) -> String {
    switch route {
    case .tailnet: MainWords.reachedOverTailscale
    case .network: MainWords.onThisNetwork
    }
  }

  private static func dot(_ dot: PanelMac.Dot) -> ViewerDot {
    switch dot {
    case .live: .live
    case .caution: .waiting
    case .open: .acting
    }
  }
}
