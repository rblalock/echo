import EchoLink
import EchoUI
import Foundation

/// The main window's state, from the app's, the visit's and the window's own. The Macs and this Mac's person and
/// problems are the panel's (``PanelPresenter``), so the panel and the sidebar never disagree.
enum MainPresenter {
  /// The window.
  ///
  /// - Parameters:
  ///   - panel: What the menu bar panel draws, whose rows the sidebar lists.
  ///   - macs: The Macs the panel lists, as found, in the same order.
  ///   - facts: What the Macs' pages say beyond their rows.
  ///   - name: This Mac's name, as other Macs see it.
  ///   - icon: This Mac's icon.
  ///   - looks: The names and icons shown for the other Macs, which the switch prompt names them by.
  ///   - canLook: Whether a look for the other Macs can help: not without this Mac's key.
  ///   - looking: Whether a look is under way.
  ///   - permissions: Whether each permission is on.
  ///   - opening: The address of the Mac being opened, if any.
  ///   - visiting: The address of the Mac open here, until its visit ends.
  ///   - visit: The visit as it shows, until it is closed or left.
  ///   - session: The window's own state.
  /// - Returns: What the window draws.
  static func state(
    panel: PanelState,
    macs: [ListedMac],
    facts: PageFacts,
    name: String,
    icon: MacIcon,
    looks: MacLooks,
    canLook: Bool,
    looking: Bool,
    permissions: [Permission: Bool],
    opening: String?,
    visiting: String?,
    visit: VisitShown?,
    session: MainSession
  ) -> MainState {
    let onStage = visit?.onStage == true
    let editor = session.editing.flatMap { editorState($0, in: macs) }
    // The visit's Mac by its row, found by what stays the same as a look finds it at another address.
    let visitRow = visit.map { visit in macs.first(where: visit.visits)?.id ?? visit.address }
    // A visit whose picture has the card keeps its Mac chosen until it is left.
    let selected = onStage ? visitRow.map(SidebarItem.mac) : selection(session.chosen, in: macs)
    let chosenVisit = selected != nil && selected == visitRow.map(SidebarItem.mac) ? visit : nil
    let shown = chosenVisit.flatMap { visitPage($0, isFullScreen: session.fullScreen.isFullScreen) }
    // The Macs being opened and open here, by their rows: the visit's own row while it is to that address.
    let row = { (address: String?) in address.map { $0 == visit?.address ? visitRow ?? $0 : $0 } }
    let visiting = row(visiting)
    var listed = panel
    listed.macs = rows(panel.macs, visiting: visiting, visit: visit)
    // Before connecting shows, a visit keeps its Mac's page, being opened, whatever the link has got to.
    let opening = row(opening) ?? (shown == nil && chosenVisit != nil ? visitRow : nil)
    let (pageHeader, pageStage) =
      shown
      ?? page(
        selected,
        panel: listed,
        macs: macs,
        facts: facts,
        canLook: canLook && !looking,
        opening: opening,
        visiting: visiting
      )
    let stage = onPage(editor, pageStage)
    let layout = WindowLayout(isFullScreen: session.fullScreen.isFullScreen, isOnStage: onStage, stage: stage)
    let chromeShare = session.fullScreen.chromeShare(window: session.size)
    var header = pageHeader
    if layout.headerRidesInBar {
      // Control bounces for nobody in the bar that is away; the control hint plays instead.
      header.pulse = 0
    }
    return MainState(
      sidebar: SidebarState(
        mode: session.sidebar.mode(onStage: onStage),
        overlay: session.sidebar.overlayShown(onStage: onStage),
        topBand: layout.headerRidesInBar ? session.fullScreen.barHeight : WindowChrome.titleBand,
        thisMac: thisMac(panel, name: name, icon: icon, permissions: permissions),
        macsHeading: panel.section,
        macs: listed.macs,
        selected: selected,
        isLooking: panel.isLooking,
        lookingTitle: panel.lookingTitle,
        add: MainWords.addMac,
        settings: MainWords.settings,
        editor: editor,
        rename: NamingWords.rename,
        editLook: NamingWords.editLook,
        toggle: SidebarToggleState(
          show: MainWords.showSidebar,
          hide: MainWords.hideSidebar,
          keys: MenuKeys.sidebar.shown
        )
      ),
      header: header,
      stage: stage,
      isOnStage: onStage,
      layout: layout,
      isResizing: session.isResizing,
      windowButtons: session.windowButtons,
      band: session.fullScreen.band,
      chromeShare: chromeShare,
      pictureRoom: MainLayout.pictureRoom(
        window: session.size,
        isFullScreen: session.fullScreen.isFullScreen,
        band: session.fullScreen.band,
        chromeShare: chromeShare
      ),
      prompt: prompt(session.switching, visit: visit, macs: macs, looks: looks),
      hint: hint(onStage ? visit : nil, plays: session.hintPlays)
    )
  }

  /// The question before leaving the Mac open for the one picked, while it stands: over the visit it was picked during,
  /// which let this one in and hasn't ended.
  ///
  /// - Parameters:
  ///   - ask: The Mac picked, if any.
  ///   - visit: The visit open, if any.
  ///   - macs: The Macs listed.
  ///   - looks: The names shown for them.
  /// - Returns: The question, if it stands.
  static func prompt(_ ask: SwitchAsk?, visit: VisitShown?, macs: [ListedMac], looks: MacLooks) -> SwitchPromptState? {
    guard let ask, let visit, ask.visit == visit.serial, visit.letIn, !visit.ended,
      let other = macs.first(where: { $0.choiceID == ask.choiceID })
    else {
      return nil
    }
    let open = visit.chrome.name
    let look = looks.look(of: other)
    return SwitchPromptState(
      title: MainWords.leave(open, for: look.shownName(own: other.name)),
      line: MainWords.oneAtATime(open),
      stay: MainWords.stay,
      confirm: MainWords.switchMacs
    )
  }

  // The editor for the Mac being changed, at its row as the window lists it now; none once it is no longer listed.
  private static func editorState(_ edit: MacEdit, in macs: [ListedMac]) -> MacEditorState? {
    switch edit.mac {
    case .thisMac:
      return MacEditorPresenter.state(edit, target: .thisMac)
    case .other(let id):
      return macs.first { $0.choiceID == id }
        .map { MacEditorPresenter.state(edit, target: .mac($0.id)) }
    }
  }

  // A Mac's page carries the editor while it is changed from there.
  private static func onPage(_ editor: MacEditorState?, _ stage: StageState) -> StageState {
    guard case .mac(var page) = stage, let editor, editor.shows(.mac(page.id), at: .onPage) else {
      return stage
    }
    page.editor = editor
    return .mac(page)
  }

  // The control shortcut takes control, said as a visit's picture first arrives, when the Mac lets this one control
  // it, and again each time the window asks while the picture has the screen.
  private static func hint(_ visit: VisitShown?, plays: Int) -> ControlHintState? {
    guard let visit, visit.chrome.canControl || visit.chrome.controlReturns else {
      return nil
    }
    return ControlHintState(
      keys: visit.chrome.controlNote.keys,
      words: MainWords.takesControl,
      visit: visit.serial,
      plays: plays
    )
  }

  // The Mac open here says in its row what the header says of it, with the blue dot, or the orange one while it waits.
  private static func rows(_ rows: [PanelMac], visiting: String?, visit: VisitShown?) -> [PanelMac] {
    guard let visit, let visiting else {
      return rows
    }
    return rows.map { row in
      guard row.id == visiting else {
        return row
      }
      var open = row
      (open.detail, open.dot) = (visit.chrome.status, visit.chrome.dot == .waiting ? .caution : .open)
      return open
    }
  }

  // A visit on the card: connecting with its rings, a message, or the picture with its controls in the header, and
  // Disconnect there once the Mac let this one in; its full-screen button leaves full screen in it. For its first
  // moments, before connecting shows, the Mac's page stays: nil.
  private static func visitPage(_ visit: VisitShown, isFullScreen: Bool) -> (HeaderState, StageState)? {
    var chrome = visit.chrome
    ViewerPresenter.labelFullScreenButton(&chrome, isFullScreen: isFullScreen)
    let stage: StageState
    if let message = chrome.message {
      stage = message.isBusy ? .connecting(message) : .message(message)
    } else if chrome.hasPicture {
      stage = .picture
    } else {
      return nil
    }
    let header = HeaderState(
      name: chrome.name,
      status: chrome.status,
      dot: chrome.dot,
      controls: chrome.hasPicture && chrome.message == nil ? chrome : nil,
      leave: chrome.trailing,
      pulse: visit.pulse
    )
    return (header, stage)
  }

  /// The row chosen: the person's choice while it is still listed, wherever a look found it, else the first Mac,
  /// else none.
  ///
  /// - Parameters:
  ///   - chosen: The person's choice.
  ///   - macs: The Macs listed.
  /// - Returns: The row, a Mac by its row's id.
  static func selection(_ chosen: Chosen?, in macs: [ListedMac]) -> SidebarItem? {
    if chosen == .add {
      return .add
    }
    if case .mac(let choice) = chosen, let mac = macs.first(where: { $0.choiceID == choice }) {
      return .mac(mac.id)
    }
    return macs.first.map { .mac($0.id) }
  }

  // This Mac: shared or not, or, while shared, what it still needs, which a click opens Settings for; then the person
  // using it and any problem, as the panel has them.
  private static func thisMac(
    _ panel: PanelState,
    name: String,
    icon: MacIcon,
    permissions: [Permission: Bool]
  ) -> ThisMacState {
    let needs: String? =
      if !panel.isSharing {
        nil
      } else if permissions[.screenRecording] == false {
        MainWords.needsScreenRecording
      } else if permissions[.accessibility] == false {
        MainWords.cantBeControlled
      } else {
        nil
      }
    return ThisMacState(
      heading: MainWords.thisMac,
      name: name,
      symbol: icon.symbol,
      line: needs ?? (panel.isSharing ? MainWords.thisMacShared : MainWords.thisMacNotShared),
      needsFix: needs != nil,
      isSharing: panel.isSharing,
      shareLabel: panel.shareTitle,
      person: panel.person,
      callout: panel.callout,
      problemLine: panel.problemLine
    )
  }
}
