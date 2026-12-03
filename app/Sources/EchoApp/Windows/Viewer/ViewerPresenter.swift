import EchoUI
import EchoViewer
import EchoWire
import Foundation

/// The viewer window's chrome, from where the visit has got to.
enum ViewerPresenter {
  /// The chrome.
  ///
  /// - Parameters:
  ///   - name: The other Mac's name.
  ///   - phase: Where the visit has got to.
  ///   - mode: Watching or controlling, as the person chose; while the picture is paused, what comes back with it.
  ///   - scale: Fit or 100%.
  ///   - showsStats: Whether the stats show.
  ///   - connectingShown: Whether connecting has lasted long enough to show.
  ///   - passingNote: A note shown for a few seconds, if any.
  ///   - fullScreen: Whether the window is in full screen, so its button leaves it.
  /// - Returns: What the window draws around and over the picture.
  static func chrome(
    name: String,
    phase: ViewerPhase,
    mode: ViewerMode,
    scale: ViewerScale,
    showsStats: Bool,
    connectingShown: Bool,
    passingNote: String?,
    fullScreen: Bool
  ) -> ViewerChromeState {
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
      fullScreen: fullScreen ? ViewerWords.exitFullScreen : ViewerWords.fullScreen,
      fullScreenSymbol: fullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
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
        keys: ViewerWords.controlKeys,
        tail: ViewerWords.givesBack
      ),
      statsLines: []
    )
    switch phase {
    case .connecting:
      state.status = ViewerWords.connectingState
      state.trailing = ViewerWords.cancel
      state.message =
        connectingShown
        ? message(nil, busy: true, ViewerWords.connecting(name), ViewerWords.connectingBody) : .blank
    case .waiting(let code, let matched):
      state.status = ViewerWords.waitingState
      state.dot = .waiting
      state.trailing = ViewerWords.cancel
      state.message = ViewerMessage(
        symbol: nil,
        isBusy: matched,
        title: ViewerWords.approveOn(name),
        body: matched ? ViewerWords.matchedBody : ViewerWords.waitingBody,
        code: code.digits,
        action: matched ? nil : ViewerAction(title: ViewerWords.codesMatch, event: .codesMatch, isDefault: true)
      )
    case .connected(let watching):
      picture(&state, watching, name: name, mode: mode, passingNote: passingNote, connectingShown: connectingShown)
      // Paused, as while reconnecting: nothing typed goes until it answers.
      if watching.silent {
        state.controlReturns = state.canControl && mode == .controlling
        state.status = ViewerWords.notAnsweringState
        state.dot = .waiting
        state.canControl = false
        state.mode = .watching
        state.note = nil
        state.reconnecting = ViewerWords.notAnswering(name)
        state.reconnectingDetail = ViewerWords.reconnectingDetail
      }
    case .reconnecting(let watching):
      picture(&state, watching, name: name, mode: .watching, passingNote: nil, connectingShown: connectingShown)
      state.controlReturns = state.canControl && mode == .controlling
      state.status = ViewerWords.reconnectingState
      state.dot = .waiting
      state.canControl = false
      state.note = nil
      state.reconnecting = ViewerWords.reconnecting
      state.reconnectingDetail = ViewerWords.reconnectingDetail
    case .ended(let ending):
      state.trailing = ViewerWords.close
      state.message = ended(ending, name: name, &state)
    }
    // The shortcut is named only while it does something.
    if state.canControl {
      state.watchHelp = ViewerWords.modeHelp(state.watch)
      state.controlHelp = ViewerWords.modeHelp(state.control)
    }
    return state
  }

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

  private static func ended(_ ending: ViewerEnding, name: String, _ state: inout ViewerChromeState) -> ViewerMessage {
    switch ending {
    case .cantReach:
      state.status = ViewerWords.cantReachState
      return message(nil, ViewerWords.cantReach(name), ViewerWords.cantReachBody)
    case .notApproved:
      state.status = ViewerWords.notApprovedState
      var no = message("hand.raised", ViewerWords.saidNo(name), ViewerWords.notApprovedBody)
      no.action = ViewerAction(title: ViewerWords.askAgain, event: .askAgain)
      return no
    case .lostPairing:
      state.status = ViewerWords.lostPairingState
      return message("link.badge.plus", ViewerWords.lostPairing(name), ViewerWords.lostPairingBody(name))
    case .otherKey:
      state.status = ViewerWords.otherKeyState
      return message("exclamationmark.shield", ViewerWords.otherKey(name), ViewerWords.otherKeyBody(name))
    case .stopped:
      state.status = ViewerWords.stoppedState
      return message("stop.circle", ViewerWords.stopped(name), ViewerWords.stoppedBody)
    case .otherVersion(newer: true):
      state.status = ViewerWords.otherVersionState
      return message("arrow.triangle.2.circlepath", ViewerWords.newerVersion(name), ViewerWords.updateThisMac(name))
    case .otherVersion(newer: false):
      state.status = ViewerWords.otherVersionState
      return message("arrow.triangle.2.circlepath", ViewerWords.olderVersion(name), ViewerWords.updateOtherMac(name))
    case .cantDraw:
      state.status = ViewerWords.noPictureState
      return message("display.trianglebadge.exclamationmark", ViewerWords.cantDrawTitle, ViewerWords.cantDraw)
    }
  }

  private static func picture(
    _ state: inout ViewerChromeState,
    _ watching: Watching,
    name: String,
    mode: ViewerMode,
    passingNote: String?,
    connectingShown: Bool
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
      state.message = message("lock", ViewerWords.locked(name), ViewerWords.lockedBody)
      return
    }
    if let problem = watching.pictureProblem {
      state.status = ViewerWords.noPictureState
      // Only a Mac without Screen Recording is told to turn it on; any other stop can be tried again from here.
      if problem == .screenRecordingOff {
        state.message = message(
          "display.trianglebadge.exclamationmark",
          ViewerWords.noPicture(name),
          ViewerWords.noPictureBody
        )
      } else {
        state.message = retryable(ViewerWords.pictureStopped(name), ViewerWords.pictureStoppedBody)
      }
      return
    }
    if watching.cantDecode {
      state.status = ViewerWords.noPictureState
      state.message = retryable(ViewerWords.cantDecode(name), ViewerWords.cantDecodeBody)
      return
    }
    // Until a frame is drawn, the stage stays as it was: blank for a quick connect, Connecting once it has taken a
    // moment, so nothing flashes between the two or fades in before there is a picture to show.
    guard watching.display != nil, watching.pictureShown, !watching.retrying else {
      state.status = ViewerWords.connectingState
      state.message =
        connectingShown || watching.retrying
        ? message(nil, busy: true, ViewerWords.connecting(name), ViewerWords.connectingBody) : .blank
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

  private static func retryable(_ title: String, _ body: String) -> ViewerMessage {
    var stopped = message("display.trianglebadge.exclamationmark", title, body)
    stopped.action = ViewerAction(title: ViewerWords.tryAgain, event: .retryPicture)
    return stopped
  }

  private static func message(_ symbol: String?, busy: Bool = false, _ title: String, _ body: String)
    -> ViewerMessage
  {
    ViewerMessage(symbol: symbol, isBusy: busy, title: title, body: body)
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
