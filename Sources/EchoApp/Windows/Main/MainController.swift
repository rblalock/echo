import AppKit
import EchoUI
import Observation

/// The main window's own state and what the person does in it: the row chosen, how the sidebar stands, and the
/// window's size and full screen. What the window draws is the app's state, the visit's and this, through
/// ``MainPresenter``.
@Observable
final class MainController {
  /// The window's own state, changed only by the controller and its extensions.
  var session: MainSession {
    didSet { coverPicture() }
  }

  /// The app's state, which the window's own extensions read too.
  @ObservationIgnored let echo: EchoController
  @ObservationIgnored let preferences: Preferences
  @ObservationIgnored let permissions: PermissionWatch
  /// The picture a visit shows on the card, which the window's own changes reach directly.
  @ObservationIgnored let pane: PicturePane
  @ObservationIgnored private let router: PanelRouter
  @ObservationIgnored private let openSettings: (SettingsSection?) -> Void
  @ObservationIgnored private let toggleFullScreen: () -> Void
  // The visit as last seen, as the sidebar and the control hint saw it, and the following that sees it change.
  @ObservationIgnored private var lastSeen: VisitShown?
  @ObservationIgnored private var hintMoment: HintMoment?
  /// What macOS proposed for the screen's edges as the window went into full screen (``ScreenEdges``), kept out of
  /// the window's state, as nothing draws from it.
  @ObservationIgnored var proposedScreenOptions: NSApplication.PresentationOptions = []
  @ObservationIgnored private var visitFollowing: Following?

  /// Creates the controller, with the sidebar as the person last left it.
  ///
  /// - Parameters:
  ///   - echo: The app's state.
  ///   - preferences: What the person chose.
  ///   - permissions: Whether each permission is on, watched while the window is open.
  ///   - pane: The picture a visit shows on the card.
  ///   - checkUpdates: Opens the update card in the main window.
  ///   - openSettings: Opens Settings, at a section if one is given.
  ///   - openSetup: Opens Setup.
  ///   - toggleFullScreen: Enters or leaves full screen, which is the window's own.
  init(
    echo: EchoController,
    preferences: Preferences,
    permissions: PermissionWatch,
    pane: PicturePane,
    checkUpdates: @escaping () -> Void,
    openSettings: @escaping (SettingsSection?) -> Void,
    openSetup: @escaping () -> Void,
    toggleFullScreen: @escaping () -> Void
  ) {
    self.echo = echo
    self.preferences = preferences
    self.permissions = permissions
    self.pane = pane
    router = PanelRouter(
      echo: echo,
      checkUpdates: checkUpdates,
      open: { [echo] in echo.open($0) },
      openSettings: openSettings,
      openSetup: openSetup
    )
    self.openSettings = openSettings
    self.toggleFullScreen = toggleFullScreen
    session = MainSession(sidebar: SidebarFit(hidden: preferences.sidebarHidden))
    visitFollowing = follow { [echo] in
      echo.viewer?.shown
    } apply: { [weak self] in
      self?.visitChanged($0)
    }
  }

  /// What the window draws.
  var state: MainState {
    // While a name or icon is being changed, everything here shows the draft.
    let looks = session.editing?.shown(over: echo.looks) ?? echo.looks
    return MainPresenter.state(
      panel: echo.panel(looks: looks),
      macs: echo.directory.listed,
      facts: facts,
      name: looks.thisMac.shownName(own: echo.ownName),
      icon: looks.thisMac.shownIcon(own: echo.ownName),
      looks: looks,
      canLook: echo.canLook,
      looking: echo.isLooking,
      permissions: permissions.states,
      opening: echo.viewer?.connection.opening,
      visiting: echo.viewer?.visiting,
      visit: visit,
      session: session
    )
  }

  // What the Macs' pages say beyond their rows.
  private var facts: PageFacts {
    let listed = echo.directory.listed
    let routes = listed.compactMap { mac in
      mac.address.flatMap { echo.directory.route(to: $0) }
        .map { (mac.id, $0) }
    }
    return PageFacts(
      unpaired: Set(echo.otherMacs.map(\.id)),
      routes: Dictionary(routes, uniquingKeysWith: { first, _ in first }),
      lastOpened: preferences.lastOpened
    )
  }

  /// Whether the window asks before leaving the Mac open for another.
  var prompting: Bool {
    MainPresenter.prompt(session.switching, visit: visit, macs: echo.directory.listed, looks: echo.looks) != nil
  }

  /// The visit open, as it shows, if any.
  var visit: VisitShown? {
    echo.viewer?.shown
  }

  /// Whether a visit's picture has the card.
  var onStage: Bool {
    visit?.onStage == true
  }

  /// Whether the sidebar shows over the card now, which Esc puts away.
  var overlayShown: Bool {
    session.sidebar.overlayShown(onStage: onStage)
  }

  /// Handles what the person does in the window.
  ///
  /// - Parameter event: What they did.
  func send(_ event: MainEvent) {
    // Anything else done in the window, as a click on another row or a new edit, keeps the name being changed, as a
    // click away from the editor does.
    if !event.changesLook {
      keepLook()
    }
    switch event {
    case .select(let item):
      choose(item)
    case .panel(let event):
      router.handle(event)
    case .fixSharing:
      openSettings(.sharing)
    case .toggleSidebar:
      toggleSidebar()
    case .dismissSidebarOverlay:
      session.sidebar = session.sidebar.dismissed()
    case .open(let id):
      open(id)
    case .lookAgain:
      echo.lookForMacs()
    case .viewer(let event):
      let leaves = session.leavesFullScreen(on: event, onStage: onStage)
      echo.viewer?.send(event)
      if leaves {
        toggleFullScreen()
      }
    case .toggleFullScreen:
      toggleFullScreen()
    case .stay:
      session.switching = nil
    case .confirmSwitch:
      confirmSwitch()
    case .edit(let target, let place):
      edit(target, at: place)
    case .editor(let event):
      changeLook(event)
    }
  }

  /// Opens a Mac on the card, choosing it: from its page, or from the panel, where a Mac open here gives way at once,
  /// as the row said Switch. The Mac open gives way before the window's own state changes, in one step, so nothing
  /// over its picture is ever put away while it is still open.
  ///
  /// - Parameter id: The Mac's row, by its address.
  func open(_ id: String) {
    echo.open(id)
    var next = session
    next.chosen = choice(ofRow: id) ?? next.chosen
    next.sidebar = next.sidebar.dismissed()
    next.switching = nil
    session = next
  }

  // A row picked while a visit is open does what ``SwitchChoice`` says. The window's state changes in one step, so the
  // sidebar over the picture goes as the question comes, and the picture is never uncovered in between.
  private func choose(_ item: SidebarItem) {
    let mac = echo.directory.listed.first { item == .mac($0.id) }
    guard let picked = mac.map({ Chosen.mac(choiceID: $0.choiceID) }) ?? (item == .add ? .add : nil) else {
      return
    }
    var next = session
    next.sidebar = next.sidebar.dismissed()
    switch SwitchChoice.of(picked, isVisited: mac.map { visit?.visits($0) == true } ?? false, visit: visit) {
    case .stay:
      break
    case .ask:
      if case .mac(let id) = picked, let visit {
        next.switching = SwitchAsk(choiceID: id, visit: visit.serial)
      }
    case .leaveAndChoose:
      echo.viewer?.disconnect()
      next.chosen = picked
    case .choose:
      next.chosen = picked
    }
    session = next
  }

  // Starts changing a Mac's look, keeping any other change still open. A name isn't changed in place under the switch
  // prompt, or in a sidebar no longer showing, as when a double-click's first click put it away.
  private func edit(_ target: EditTarget, at place: EditPlace) {
    keepLook()
    guard place != .inPlace || (session.switching == nil && sidebarShown) else {
      return
    }
    let looks = echo.looks
    switch target {
    case .thisMac:
      session.editing = MacEdit(.thisMac, place: place, own: echo.ownName, look: looks.thisMac)
    case .mac(let id):
      guard let mac = echo.directory.listed.first(where: { $0.id == id }) else {
        return
      }
      session.editing = MacEdit(.other(id: mac.choiceID), place: place, own: mac.name, look: looks.look(of: mac))
    }
  }

  // Keeps the name being changed as it shows, if one is.
  func keepLook() {
    changeLook(.save)
  }

  private func changeLook(_ event: MacEditorEvent) {
    var editing = session.editing
    let keeping = MacEdit.answer(event, to: &editing)
    session.editing = editing
    if let keeping {
      echo.send(keeping)
    }
  }

  // Switch opens the Mac picked, while the question is still over the visit it was asked during.
  private func confirmSwitch() {
    guard let ask = session.switching, ask.visit == visit?.serial,
      let mac = echo.directory.listed.first(where: { $0.choiceID == ask.choiceID })
    else {
      session.switching = nil
      return
    }
    open(mac.id)
  }

  // A row's choice, kept by what stays the same wherever a look finds the Mac.
  private func choice(ofRow id: String) -> Chosen? {
    echo.directory.listed.first { $0.id == id }
      .map { .mac(choiceID: $0.choiceID) }
  }

  // As a visit's picture arrives on the card or leaves it, the sidebar shown over the card goes; a question about
  // switching goes with the visit it was asked over; and the control hint may play again.
  private func visitChanged(_ visit: VisitShown?) {
    let seen = lastSeen
    lastSeen = visit
    let onStage = visit?.onStage == true
    var next = session
    if onStage != (seen?.onStage == true) {
      next.sidebar = next.sidebar.dismissed()
      // What the edit was shown from may go with the sidebar: what it shows is kept.
      next.editing = nil
      keepLook()
    }
    if let ask = next.switching, !onStage || ask.visit != visit?.serial || visit?.ended != false {
      next.switching = nil
    }
    replayHintIfDue(&next)
    if next != session {
      session = next
    }
  }

  /// Plays the control hint again when ``HintMoment`` says so, from the moment last seen to the one `next` makes.
  ///
  /// - Parameter next: The window's state to come.
  func replayHintIfDue(_ next: inout MainSession) {
    let moment = visit.map { visit in
      HintMoment(
        visit: visit.serial,
        pulse: visit.pulse,
        watching: visit.chrome.chosen == .watching,
        hasScreen: visit.onStage && next.fullScreen.isFullScreen && next.fullScreen.hasLanded
      )
    }
    if let moment, moment.replaysHint(after: hintMoment) {
      next.hintPlays += 1
    }
    hintMoment = moment
  }

  private func coverPicture() {
    echo.viewer?.cover(session.coversPicture(onStage: onStage))
  }
}
