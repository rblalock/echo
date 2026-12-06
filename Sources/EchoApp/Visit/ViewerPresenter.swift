import EchoLink
import EchoUI
import EchoViewer
import EchoWire
import Foundation

/// What a visit shows on the main window's card and in its header, from where the visit has got to.
enum ViewerPresenter {
  /// The chrome.
  ///
  /// - Parameters:
  ///   - macs: The two Macs' names and icons; this Mac's name is for a fix the person at the other Mac makes.
  ///   - phase: Where the visit has got to.
  ///   - mode: Watching or controlling, as the person chose; while the picture is paused, what comes back with it.
  ///   - scale: Fit or 100%.
  ///   - showsStats: Whether the stats show.
  ///   - connectingShown: Whether connecting has lasted long enough to show.
  ///   - reconnectingShown: Whether a paused picture has been paused long enough to say Reconnecting over it.
  ///   - stillWaiting: Whether the wait shown has lasted long enough to say what to check.
  ///   - passingNote: A note shown for a few seconds, if any.
  ///   - pairAgainFailed: Why Pair Again… couldn't forget the Mac at that address, if it couldn't.
  ///   - shortcut: The shortcut that takes control and gives it back.
  /// - Returns: What the window draws around and over the picture.
  static func chrome(
    macs: VisitMacs,
    phase: ViewerPhase,
    mode: ViewerMode,
    scale: ViewerScale,
    showsStats: Bool,
    connectingShown: Bool,
    reconnectingShown: Bool,
    stillWaiting: Bool,
    passingNote: String?,
    pairAgainFailed: String?,
    shortcut: ControlShortcut
  ) -> ViewerChromeState {
    let name = macs.name
    var state = ViewerChromeState(
      name: name,
      status: "",
      dot: .resting,
      hasPicture: false,
      mode: .watching,
      canControl: false,
      watch: ViewerWords.watch,
      control: ViewerWords.control,
      stats: ViewerWords.stats,
      fit: ViewerWords.fit,
      actual: ViewerWords.actual,
      scale: scale,
      modeLabel: ViewerWords.modeLabel,
      watchHelp: ViewerWords.watch,
      controlHelp: ViewerWords.control,
      scaleLabel: ViewerWords.scaleLabel,
      fullScreen: ViewerWords.fullScreen,
      fullScreenSymbol: enterSymbol,
      displays: [],
      shownDisplayName: nil,
      showsStats: showsStats,
      trailing: ViewerWords.disconnect,
      message: nil,
      reconnecting: nil,
      reconnectingDetail: nil,
      note: nil,
      controlNote: ControlNote(
        lead: ViewerWords.controlNote(name),
        keys: shortcut.capped,
        tail: ViewerWords.givesBack
      ),
      statsLines: []
    )
    let figures = (other: macs.icon.symbol, here: macs.thisMacIcon.symbol)
    switch phase {
    case .connecting:
      // Cancel is under the words once connecting shows; until then the Mac's page stays, with nothing to cancel.
      state.status = ViewerWords.connectingState
      state.dot = .waiting
      state.trailing = nil
      state.message = connectingShown ? connecting(name, still: stillWaiting, cancel: true) : nil
    case .waiting(let code, let matched):
      state.status = ViewerWords.waitingState
      state.dot = .waiting
      state.trailing = ViewerWords.cancel
      // Pairing names the other Mac as it names itself, as its own screen does.
      state.message =
        matched ? allowThere(macs.ownName, device: figures.other, code: code) : compare(macs.ownName, code: code)
    case .connected(let watching):
      picture(
        &state,
        watching,
        name: name,
        macs: figures,
        mode: mode,
        passingNote: passingNote,
        connectingShown: connectingShown,
        stillWaiting: stillWaiting
      )
      // Silent: paused as while reconnecting, as a standby link may take over at any moment.
      if watching.silent {
        pause(&state, name: name, chosen: mode, reconnectingShown: reconnectingShown, stillWaiting: stillWaiting)
      }
    case .reconnecting(let watching) where ReconnectRule.reopens(watching):
      // It was showing why there was no picture, so there is none to pause: the window says what is happening.
      state.status = ViewerWords.reconnectingState
      state.dot = .waiting
      state.message = ViewerMessage(
        device: figures.other,
        badge: orange(ViewerFigure.reopening),
        title: ViewerWords.reopening(name),
        body: ViewerWords.reopeningBody,
        waiting: ViewerWords.reconnecting
      )
    case .reconnecting(let watching):
      picture(
        &state,
        watching,
        name: name,
        macs: figures,
        mode: .watching,
        passingNote: nil,
        connectingShown: connectingShown,
        stillWaiting: false
      )
      pause(&state, name: name, chosen: mode, reconnectingShown: reconnectingShown, stillWaiting: stillWaiting)
    case .ended(let ending):
      // The message has its own Close, which Esc presses.
      state.trailing = nil
      state.message = ended(
        ending,
        name: name,
        thisMac: macs.thisMac,
        macs: figures,
        pairAgainFailed: pairAgainFailed,
        &state
      )
      state.message?.escape = .close
    }
    // The shortcut is named only while it does something; greyed out, Control says why, as the note does.
    if state.canControl {
      state.watchHelp = ViewerWords.modeHelp(state.watch, keys: shortcut.shown)
      state.controlHelp = ViewerWords.modeHelp(state.control, keys: shortcut.shown)
    } else if let note = state.note {
      state.controlHelp = note
    }
    return state
  }

  // A picture that isn't live: dimmed, Reconnecting in the header, and nothing typed is sent, control coming back with
  // the next picture if it was on; the chip says so over it once the pause has lasted, so a short one shows little.
  private static func pause(
    _ state: inout ViewerChromeState,
    name: String,
    chosen: ViewerMode,
    reconnectingShown: Bool,
    stillWaiting: Bool
  ) {
    state.controlReturns = state.canControl && chosen == .controlling
    state.status = ViewerWords.reconnectingState
    state.dot = .waiting
    state.canControl = false
    state.mode = .watching
    state.note = nil
    state.dimmed = true
    guard reconnectingShown else {
      return
    }
    state.reconnecting = ViewerWords.reconnecting
    state.reconnectingDetail = stillWaiting ? ViewerWords.stillTrying(name) : ViewerWords.reconnectingDetail
  }

  /// The full-screen button as the window stands: into full screen, or out of it. The window knows whether it is, so it
  /// sets this on the chrome it draws.
  ///
  /// - Parameters:
  ///   - state: The chrome.
  ///   - isFullScreen: Whether the window is in full screen.
  static func labelFullScreenButton(_ state: inout ViewerChromeState, isFullScreen: Bool) {
    state.fullScreen = isFullScreen ? ViewerWords.exitFullScreen : ViewerWords.fullScreen
    state.fullScreenSymbol = isFullScreen ? leaveSymbol : enterSymbol
  }

  private static let enterSymbol = "arrow.up.left.and.arrow.down.right"
  private static let leaveSymbol = "arrow.down.right.and.arrow.up.left"

  /// The phase to show: a new session that hasn't drawn yet shows the picture its reconnect paused, under
  /// Reconnecting, rather than a blank stage between the two; but not when the new session says why its picture won't
  /// come, which only its own phase can show.
  ///
  /// - Parameters:
  ///   - phase: Where the visit has got to.
  ///   - paused: The picture a reconnect paused, while one is under way.
  /// - Returns: The phase the window shows.
  static func shown(_ phase: ViewerPhase, paused: Watching?) -> ViewerPhase {
    guard case .connected(let watching) = phase, let paused, !watching.pictureShown, watching.pictureProblem == nil,
      !watching.cantDecode
    else {
      return phase
    }
    return .reconnecting(paused)
  }

  private static func ended(
    _ ending: ViewerEnding,
    name: String,
    thisMac: String,
    macs: (other: String, here: String),
    pairAgainFailed: String?,
    _ state: inout ViewerChromeState
  ) -> ViewerMessage {
    switch ending {
    case .stopped:
      state.status = ViewerWords.stoppedState
      return ViewerMessage(
        device: macs.other,
        badge: grey(ViewerFigure.stopped),
        title: ViewerWords.stopped(name),
        body: ViewerWords.stoppedBody(name),
        secondary: close,
        action: next(ViewerWords.openAgain, .again)
      )
    case .cantReach(let afterDrop):
      state.status = afterDrop ? ViewerWords.lostState : ViewerWords.cantReachState
      return ViewerMessage(
        device: macs.other,
        badge: grey(ViewerFigure.noSignal),
        title: afterDrop ? ViewerWords.lost(name) : ViewerWords.cantReach(name),
        body: afterDrop ? ViewerWords.lostBody(name) : ViewerWords.cantReachBody(name),
        secondary: close,
        action: next(ViewerWords.tryAgain, .again)
      )
    case .notApproved:
      state.status = ViewerWords.notAllowedState
      return ViewerMessage(
        device: macs.other,
        badge: grey(ViewerFigure.notAllowed),
        title: ViewerWords.notAllowed(name),
        body: ViewerWords.notAllowedBody(name),
        secondary: close,
        action: next(ViewerWords.askAgain, .again)
      )
    case .lostPairing:
      state.status = ViewerWords.lostPairingState
      return ViewerMessage(
        device: macs.other,
        badge: grey(ViewerFigure.unpaired),
        title: ViewerWords.lostPairing(name),
        body: ViewerWords.lostPairingBody(name, thisMac),
        secondary: close,
        action: next(ViewerWords.tryAgain, .again),
        help: ViewerWords.onMac(name),
        helpPath: ViewerWords.forgetPath(thisMac)
      )
    case .otherKey:
      // Take care: Return closes, so pairing with a Mac that may not be this one's is always a choice.
      state.status = ViewerWords.otherKeyState
      state.dot = .waiting
      return ViewerMessage(
        device: macs.other,
        badge: orange(ViewerFigure.caution),
        title: ViewerWords.otherKey(name),
        body: ViewerWords.otherKeyBody,
        secondary: ViewerAction(title: ViewerWords.pairAgain, event: .pairAgain),
        action: next(ViewerWords.close, .close),
        help: pairAgainFailed
      )
    case .otherVersion(newer: true):
      state.status = ViewerWords.needsUpdateState
      return ViewerMessage(
        device: macs.here,
        badge: grey(ViewerFigure.download),
        title: ViewerWords.newerThere(name),
        body: ViewerWords.newerThereBody(name),
        secondary: close,
        action: next(ViewerWords.downloadUpdate, .download)
      )
    case .otherVersion(newer: false):
      state.status = ViewerWords.otherVersionState
      return ViewerMessage(
        device: macs.other,
        badge: grey(ViewerFigure.download),
        title: ViewerWords.olderThere(name),
        body: ViewerWords.olderThereBody(name),
        secondary: close,
        action: next(ViewerWords.tryAgain, .again)
      )
    case .cantDraw:
      // Nothing here can change it, so nothing offers to try again.
      state.status = ViewerWords.noPictureState
      return ViewerMessage(
        device: macs.here,
        badge: grey(ViewerFigure.failed),
        title: ViewerWords.cantDrawTitle,
        body: ViewerWords.cantDraw(name),
        action: next(ViewerWords.close, .close)
      )
    case .codesDiffer:
      state.status = ViewerWords.codesDifferState
      return ViewerMessage(
        device: macs.other,
        badge: grey(ViewerFigure.differ),
        title: ViewerWords.nothingShared,
        body: ViewerWords.codesDifferBody(name),
        secondary: ViewerAction(title: ViewerWords.tryAgain, event: .again),
        action: next(ViewerWords.close, .close)
      )
    }
  }

  private static func picture(
    _ state: inout ViewerChromeState,
    _ watching: Watching,
    name: String,
    macs: (other: String, here: String),
    mode: ViewerMode,
    passingNote: String?,
    connectingShown: Bool,
    stillWaiting: Bool
  ) {
    if watching.displays.count > 1 {
      state.displays = watching.displays.enumerated()
        .map { index, display in display.name.isEmpty ? ViewerWords.display(index + 1) : display.name }
      let shown = watching.displays.firstIndex { $0.id == watching.display?.id } ?? 0
      state.shownDisplayName = state.displays[shown]
      state.shownDisplay = shown
    }
    if watching.locked {
      state.status = ViewerWords.lockedState
      state.dot = .waiting
      state.message = ViewerMessage(
        device: macs.other,
        badge: orange(ViewerFigure.locked),
        title: ViewerWords.locked(name),
        body: ViewerWords.lockedBody(name),
        waiting: ViewerWords.waitingToUnlock(name)
      )
      return
    }
    // Only a Mac without Screen Recording waits on someone there; any other stop can be tried again from here.
    if watching.pictureProblem == .screenRecordingOff {
      state.status = ViewerWords.waitingTitle(name)
      state.dot = .waiting
      state.message = ViewerMessage(
        device: macs.other,
        badge: orange(ViewerFigure.recording),
        title: ViewerWords.noPicture(name),
        body: ViewerWords.noPictureBody(name),
        waiting: ViewerWords.waitingFor(name)
      )
      return
    }
    if watching.pictureProblem != nil {
      state.status = ViewerWords.noPictureState
      state.message = ViewerMessage(
        device: macs.other,
        badge: grey(ViewerFigure.failed),
        title: ViewerWords.pictureStopped(name),
        body: ViewerWords.pictureStoppedBody(name),
        action: next(ViewerWords.tryAgain, .retryPicture),
        help: ViewerWords.pictureStoppedHelp(name)
      )
      return
    }
    if watching.cantDecode {
      state.status = ViewerWords.noPictureState
      state.message = ViewerMessage(
        device: macs.here,
        badge: grey(ViewerFigure.failed),
        title: ViewerWords.cantDecode(name),
        body: ViewerWords.cantDecodeBody,
        action: next(ViewerWords.tryAgain, .retryPicture),
        help: ViewerWords.cantDecodeHelp
      )
      return
    }
    // Until a frame is drawn, the stage stays as it was: the Mac's page for a quick connect, Connecting once it has
    // taken a moment, so nothing flashes between the two or fades in before there is a picture to show. The Mac let
    // this one in, so Disconnect keeps its place in the header, the one way out: the picture may wait on that Mac
    // until the person disconnects, as while its display sleeps.
    guard watching.display != nil, watching.pictureShown, !watching.retrying else {
      state.status = ViewerWords.connectingState
      state.dot = .waiting
      state.message = connectingShown || watching.retrying ? connecting(name, still: stillWaiting, cancel: false) : nil
      return
    }
    state.hasPicture = true
    state.statsLines = state.showsStats ? stats(watching) : []
    state.canControl = watching.control == .allowed
    state.mode = state.canControl ? mode : .watching
    state.status =
      !state.canControl
      ? ViewerWords.watchingOnlyState
      : state.mode == .controlling ? ViewerWords.controlling : ViewerWords.watching
    state.dot = state.mode == .controlling ? .acting : .live
    switch watching.control {
    case .needsAccessibility:
      state.note = ViewerWords.needsAccessibility(name)
    case .watchOnly:
      state.note = ViewerWords.watchOnly(name)
    case .allowed:
      state.note = passingNote
    }
  }

  // Connecting, with Cancel under its words only until the Mac lets this one in, when Disconnect in the header takes
  // its place.
  private static func connecting(_ name: String, still: Bool, cancel: Bool) -> ViewerMessage {
    ViewerMessage(
      isBusy: true,
      title: still ? ViewerWords.stillConnecting(name) : ViewerWords.connecting(name),
      body: still ? ViewerWords.awakeAndOnline(name) : ViewerWords.connectingBody,
      secondary: cancel ? ViewerAction(title: ViewerWords.cancel, event: .leave) : nil
    )
  }

  private static func compare(_ name: String, code: PairingCode) -> ViewerMessage {
    ViewerMessage(
      title: ViewerWords.checkCode(name),
      body: ViewerWords.checkCodeBody(name),
      codeLabel: ViewerWords.thisMacShows,
      code: code.grouped,
      secondary: ViewerAction(title: ViewerWords.theyDontMatch, event: .codesDiffer),
      action: next(ViewerWords.codesMatch, .codesMatch)
    )
  }

  private static func allowThere(_ name: String, device: String, code: PairingCode) -> ViewerMessage {
    ViewerMessage(
      device: device,
      badge: orange(ViewerFigure.matched),
      title: ViewerWords.waitingTitle(name),
      body: ViewerWords.clickAllowThere(name),
      waiting: ViewerWords.codeMatched(code.grouped)
    )
  }

  private static let close = ViewerAction(title: ViewerWords.close, event: .close)

  // The next step: drawn in the accent, and pressed by Return.
  private static func next(_ title: String, _ event: ViewerEvent) -> ViewerAction {
    ViewerAction(title: title, event: event, isDefault: true)
  }

  // Grey: it ended, and nothing is pending.
  private static func grey(_ symbol: String) -> ViewerBadge {
    ViewerBadge(symbol: symbol, tone: .ended)
  }

  // Orange: waiting on someone, or take care.
  private static func orange(_ symbol: String) -> ViewerBadge {
    ViewerBadge(symbol: symbol, tone: .waiting)
  }

  /// The stats card: how long a picture takes from screen to screen (the median, and the slowest twentieth), how
  /// often and how large it comes, the round trip, where the time goes, how sharp it is, and how many are late.
  static func stats(_ watching: Watching) -> [StatsLine] {
    let summary = watching.stats
    return [
      StatsLine(label: ViewerWords.delay, value: delay(summary)),
      StatsLine(label: ViewerWords.frames, value: summary.map { ViewerWords.perSecond($0.framesPerSecond) } ?? none),
      StatsLine(
        label: ViewerWords.picture,
        value: watching.stream.map { ViewerWords.size($0.width, $0.height) } ?? none
      ),
      StatsLine(label: ViewerWords.data, value: summary.map { bytes($0.bytesPerSecond) } ?? none),
      StatsLine(label: ViewerWords.roundTrip, value: milliseconds(watching.roundTrip)),
      StatsLine(label: ViewerWords.encode, value: milliseconds(summary?.encode)),
      StatsLine(label: ViewerWords.network, value: milliseconds(summary?.network)),
      StatsLine(label: ViewerWords.decode, value: milliseconds(summary?.decode)),
      StatsLine(label: ViewerWords.draw, value: milliseconds(summary?.present)),
      StatsLine(label: ViewerWords.quality, value: summary.map { ViewerWords.qp($0.qp) } ?? none),
      StatsLine(label: ViewerWords.late, value: summary.map { ViewerWords.lateFrames($0.late) } ?? none),
    ]
  }

  private static func delay(_ summary: StatsSummary?) -> String {
    guard let median = summary?.glass, let slowest = summary?.glassSlowest else {
      return none
    }
    return ViewerWords.delay(milliseconds(median), slowest: milliseconds(slowest))
  }

  private static let none = ViewerWords.none

  private static func milliseconds(_ duration: Duration?) -> String {
    guard let duration else {
      return none
    }
    return duration.formatted(.units(allowed: [.milliseconds], width: .narrow, fractionalPart: .hide))
  }

  private static func bytes(_ count: Int) -> String {
    ViewerWords.bytes(ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .decimal))
  }
}
