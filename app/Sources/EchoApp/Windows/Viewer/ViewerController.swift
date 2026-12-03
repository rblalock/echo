import EchoHost
import EchoLink
import EchoUI
import EchoViewer
import EchoWire
import Foundation
import Observation

/// Opening another Mac: one visit at a time, in its own window from the first moment. While pairing, both people
/// compare the code: the person at the other Mac allows, and the person here says the codes match, so a Mac in the
/// middle can never be pinned. A link that drops after the Mac let this one in is tried again under
/// ``ReconnectRule``, with the last picture paused.
@Observable
final class ViewerController {
  // A last copy made there arrives after the let go a disconnect sends, within this.
  private static let lastCopy = Duration.milliseconds(500)
  // Long enough for a let go already handed over to leave the Mac before the link closes.
  private static let letGoGoes = Duration.milliseconds(100)

  private enum Update {
    case state(ViewerState)
    case copied(ClipboardText)
  }

  private struct Visit {
    // Which visit it is, so a session's last updates never reach the next one.
    let serial: Int
    let address: String
    let name: String
    let key: KeyHash?
  }

  /// Where opening a Mac has got to, for the menu bar.
  private(set) var connection = Connection.idle

  @ObservationIgnored private let thisMac: ThisMac
  @ObservationIgnored private let preferences: Preferences
  @ObservationIgnored private let hidden: HiddenWindows
  @ObservationIgnored private let rule: ReconnectRule
  @ObservationIgnored private let onChange: () -> Void
  @ObservationIgnored private var visit: Visit?
  // Everything one visit shows and remembers, made fresh for each, so nothing of one visit reaches the next.
  @ObservationIgnored private var state = VisitState()
  @ObservationIgnored private var window: ViewerWindow?
  @ObservationIgnored private var session: ViewerSession?
  @ObservationIgnored private var input: ViewerInput?
  @ObservationIgnored private var task: Task<Void, Never>?
  @ObservationIgnored private var delay: Task<Void, Never>?
  @ObservationIgnored private var noting: Task<Void, Never>?
  @ObservationIgnored private var confirmation: CheckedContinuation<Bool, Never>?
  @ObservationIgnored private var confirming = 0
  @ObservationIgnored private var visits = 0
  @ObservationIgnored private var renderer: PictureRenderer?
  // The visit just disconnected, for the moment its last copy may still arrive, if control was taken in it.
  @ObservationIgnored private var leaving: Int?

  /// Creates the controller.
  ///
  /// - Parameters:
  ///   - thisMac: This Mac's name, certificate and paired Macs.
  ///   - preferences: Whether the stats show at first, and whether system shortcuts go to the other Mac.
  ///   - hidden: Where its windows are left out of the picture this Mac shares.
  ///   - rule: When a dropped link is tried again.
  ///   - onChange: Called after a visit moves on, so the paired Macs can be read again.
  init(
    thisMac: ThisMac,
    preferences: Preferences,
    hidden: HiddenWindows,
    rule: ReconnectRule = ReconnectRule(),
    onChange: @escaping () -> Void
  ) {
    self.thisMac = thisMac
    self.preferences = preferences
    self.hidden = hidden
    self.rule = rule
    self.onChange = onChange
  }

  /// Opens the Mac at `address`. A visit under way comes to the front instead, saying so when another Mac was asked
  /// for; one that ended gives way.
  func connect(to address: String, called name: String, expecting key: KeyHash?) {
    guard !address.isEmpty else {
      return
    }
    if let visit {
      guard case .ended = state.phase else {
        if visit.address != address {
          showNote(ViewerWords.oneAtATime(visit.name))
          redraw()
        }
        window?.show()
        return
      }
      disconnect()
    }
    visits += 1
    visit = Visit(serial: visits, address: address, name: name, key: key)
    // A new visit starts from nothing of the last: watching, fitted, out of full screen and drawing, as a new window
    // starts seen.
    state = VisitState(showsStats: preferences.showStats)
    let input = ViewerInput { [weak self] in self?.session?.send($0) }
    self.input = input
    let window = ViewerWindow(
      chrome: chrome(name),
      input: input,
      preferences: preferences,
      hidden: hidden,
      onResize: { [weak self] in self?.session?.resize($0) },
      onVisible: { [weak self] visible in
        self?.state.pictureVisible = visible
        self?.session?.showPicture(visible)
      },
      onFullScreen: { [weak self] in
        self?.state.fullScreen = $0
        self?.redraw()
      },
      onEvent: { [weak self] in self?.handle($0) },
      onClose: { [weak self] in self?.windowClosed() }
    )
    self.window = window
    renderer = PictureRenderer(layer: window.layer)
    window.show()
    // Unstructured: connecting shows only after 300 ms, so a quick connect never flashes it; cancelled with the visit.
    delay = Task { [weak self] in
      guard (try? await Task.sleep(for: Motion.connectingDelay)) != nil, let self else {
        return
      }
      self.state.connectingShown = true
      self.redraw()
    }
    start()
  }

  /// What the View menu shows of this visit.
  var menu: ViewerMenuState {
    // As the window shows it: reconnecting, paused or watch-only is watching, whatever was chosen before.
    let shown = chrome(visit?.name ?? "")
    return ViewerMenuState(
      connected: shown.hasPicture,
      canControl: shown.canControl,
      controlling: shown.canControl && shown.mode == .controlling,
      showsStats: state.showsStats,
      scale: state.scale
    )
  }

  /// Takes control, or gives it back, as the window shows it: one that shows watching takes control.
  func toggleControl() {
    let shown = chrome(visit?.name ?? "")
    set(shown.mode == .watching ? .controlling : .watching)
  }

  // Control is taken only while the window shows a picture the other Mac lets this one control, so a ⌘Esc refused,
  // or pressed while reconnecting, doesn't wait to take effect later.
  private func set(_ next: ViewerMode) {
    let shown = chrome(visit?.name ?? "")
    guard shown.hasPicture, next == .watching || shown.canControl else {
      return
    }
    state.mode = next
    if next == .controlling {
      state.tookControl = true
    }
    redraw()
  }

  /// Fits the picture to the window, or shows it one pixel per pixel.
  ///
  /// - Parameter scale: Fit, or one pixel per pixel.
  func show(scale: ViewerScale) {
    guard case .connected = state.phase else {
      return
    }
    state.scale = scale
    window?.show(scale: scale)
    redraw()
  }

  /// Enters or leaves full screen.
  func toggleFullScreen() {
    window?.toggleFullScreen()
  }

  /// Shows or hides the stats over the picture.
  func toggleStats() {
    state.showsStats.toggle()
    session?.showStats(state.showsStats)
    redraw()
  }

  /// Ends the visit as Echo quits: the let go goes out, then the link closes properly, so the other Mac ends its
  /// session at once rather than waiting for the connection to time out. Returns once it has.
  func leave() async {
    guard visit != nil else {
      return
    }
    // A visit that already ended has no link to close.
    if case .ended = state.phase {
      disconnect()
      return
    }
    let running = task
    task = nil
    // Its let go goes first; the visit's task keeps the link open while it leaves, then closes it.
    disconnect()
    try? await Task.sleep(for: Self.letGoGoes)
    running?.cancel()
    await running?.value
  }

  /// Ends the visit and closes its window. The let go goes first, and the session lasts a moment longer, so a copy
  /// made there still arrives.
  func disconnect() {
    input?.input(.letGo(LetGo()))
    answer(false)
    let task = task
    leaving = state.tookControl ? visit?.serial : nil
    let left = leaving
    // Unstructured: the old session ends a moment later; a new visit doesn't wait for it.
    Task { [weak self] in
      try? await Task.sleep(for: Self.lastCopy)
      task?.cancel()
      if self?.leaving == left {
        self?.leaving = nil
      }
    }
    self.task = nil
    delay?.cancel()
    noting?.cancel()
    session = nil
    visit = nil
    renderer = nil
    window?.dismiss()
    window = nil
    connection = .idle
    onChange()
  }

  private func windowClosed() {
    window = nil
    disconnect()
  }

  private func handle(_ event: ViewerEvent) {
    switch event {
    case .watch:
      set(.watching)
    case .control:
      set(.controlling)
    case .toggleControl:
      toggleControl()
    case .toggleStats:
      toggleStats()
    case .scale(let next):
      show(scale: next)
    case .toggleFullScreen:
      toggleFullScreen()
    case .showDisplay(let index):
      guard let displays = watched?.displays, displays.indices.contains(index) else {
        return
      }
      state.chosenDisplay = displays[index].id
      state.requested = displays[index].id
      window?.show(display: displays[index])
      if state.scale == .actual {
        window?.show(scale: .actual)
      }
    case .leave:
      disconnect()
    case .codesMatch:
      answer(true)
    case .retryPicture:
      // Unstructured: the session is an actor; the window asks for the picture once it shows the picture coming,
      // so a quick answer can't land before it.
      Task { [weak self, session] in
        await session?.retryPicture()
        self?.window?.askForPicture()
      }
    case .askAgain:
      guard case .ended = state.phase else {
        return
      }
      state.phase = .connecting
      state.connectingShown = true
      redraw()
      start()
    }
  }

  private func confirm() async -> Bool {
    answer(false)
    confirming += 1
    let question = confirming
    return await withTaskCancellationHandler {
      await withCheckedContinuation { confirmation = $0 }
    } onCancel: {
      // Unstructured: cancellation arrives off the main actor. Pairing ended, so this question, and no later one, is
      // withdrawn.
      Task { @MainActor in
        if self.confirming == question {
          self.answer(false)
        }
      }
    }
  }

  private func answer(_ matched: Bool) {
    confirmation?.resume(returning: matched)
    confirmation = nil
    if matched, case .waiting(let code, _) = state.phase {
      state.phase = .waiting(code, matched: true)
      redraw()
    }
  }

  private func start() {
    guard let visit else {
      return
    }
    task?.cancel()
    let origin = ContinuousClock.now
    let loop = VisitLoop(rule: rule, pause: { try await Task.sleep(for: $0) }, now: { origin.duration(to: .now) })
    // Unstructured: a visit lasts until it ends by itself or the person disconnects, which cancels it.
    task = Task { [weak self] in
      let ending = await loop.run(
        isCurrent: { self?.visit?.serial == visit.serial },
        attempt: { await self?.attempt(visit) },
        watched: { self?.watched },
        retrying: { wasIn in
          if let self {
            // A reconnect that got in and dropped before drawing keeps the picture paused before it, not its own
            // empty one: `paused` is set exactly while nothing has drawn since the drop.
            let picture = self.state.paused?.picture ?? wasIn
            self.state.paused = (picture, self.state.paused?.mode ?? self.state.mode)
            self.state.phase = .reconnecting(picture)
          }
          self?.state.mode = .watching
          self?.connection = .opening(visit.address)
          self?.redraw()
        }
      )
      if let ending, let self, self.visit?.serial == visit.serial {
        self.end(ending)
      }
    }
  }

  // One connection, from dial to end, and whether the Mac let this one in; nil when the visit was cancelled meanwhile.
  private func attempt(_ visit: Visit) async -> (LinkError, Duration?)? {
    let (updates, report) = AsyncStream<Update>.makeStream()
    let session = ViewerSession(
      identity: thisMac.identity,
      name: thisMac.name,
      store: thisMac.store,
      copied: { report.yield(.copied($0)) },
      report: { report.yield(.state($0)) }
    )
    self.session = session
    session.showStats(state.showsStats)
    session.showPicture(state.pictureVisible)
    state.requested = nil
    guard let renderer else {
      end(.cantDraw)
      return nil
    }
    await session.show(with: renderer.sink)
    async let running = Self.run(session, visit, report: report) { [weak self] in await self?.confirm() ?? false }
    // When the Mac let this one in, so the visit knows how long the connection lasted once in.
    var cameIn: ContinuousClock.Instant?
    for await update in updates {
      switch update {
      case .state(let reported):
        guard self.visit?.serial == visit.serial else {
          continue
        }
        if case .connected = reported, cameIn == nil {
          cameIn = .now
        }
        apply(reported, visit)
      case .copied(let text):
        // Only from a visit in which the person controlled the Mac, this one or the one just left: one only watched
        // never writes here.
        let current = self.visit?.serial == visit.serial && state.tookControl
        guard current || leaving == visit.serial else {
          continue
        }
        input?.write(text)
      }
    }
    let ended = await running
    return Task.isCancelled ? nil : (ended, cameIn.map { $0.duration(to: .now) })
  }

  private nonisolated static func run(
    _ session: ViewerSession,
    _ visit: Visit,
    report: AsyncStream<Update>.Continuation,
    confirm: @escaping @Sendable () async -> Bool
  ) async -> LinkError {
    defer { report.finish() }
    do throws(LinkError) {
      try await session.connect(to: visit.address, called: visit.name, expecting: visit.key) { _ in await confirm() }
      return .closed
    } catch {
      return error
    }
  }

  private var watched: Watching? {
    switch state.phase {
    case .connected(let watching), .reconnecting(let watching): watching
    default: nil
    }
  }

  private func apply(_ update: ViewerState, _ visit: Visit) {
    switch update {
    case .connecting:
      if case .reconnecting = state.phase {
        return
      }
      state.phase = .connecting
      connection = .opening(visit.address)
    case .comparing(let code):
      state.phase = .waiting(code, matched: false)
      connection = .opening(visit.address)
    case .connected(let watching):
      if let chosen = state.chosenDisplay, watching.display?.id != chosen, state.requested != chosen,
        let display = watching.displays.first(where: { $0.id == chosen })
      {
        // The display the person chose, asked for once by this session, which starts on the Mac's first.
        state.requested = chosen
        window?.newSession()
        window?.show(display: display)
      } else if let display = watching.display, display != watched?.display || watched == nil {
        // A new session, as after a reconnect, needs the size even when the window's is unchanged.
        if watched?.display == nil {
          window?.newSession()
        }
        state.requested = display.id
        window?.show(display: display)
        if state.scale == .actual {
          window?.show(scale: .actual)
        }
      }
      if watching.clipboardNotAllowed, watched?.clipboardNotAllowed != true {
        showNote(ViewerWords.clipboardNotAllowed(visit.name))
      }
      state.phase = .connected(watching)
      if watching.pictureShown, let paused = state.paused {
        state.mode = paused.mode
        state.paused = nil
      }
      if watching.control != .allowed {
        state.mode = .watching
      }
      connection = watching.display == nil ? .opening(visit.address) : .idle
    }
    redraw()
  }

  private func end(_ ending: ViewerEnding) {
    state.paused = nil
    state.phase = .ended(ending)
    state.mode = .watching
    connection = .idle
    redraw()
    onChange()
  }

  private func showNote(_ note: String) {
    state.passingNote = note
    noting?.cancel()
    // Unstructured: the note shows for a few seconds; cancelled with the visit.
    noting = Task { [weak self] in
      guard (try? await Task.sleep(for: Motion.passingNote)) != nil else {
        return
      }
      self?.state.passingNote = nil
      self?.redraw()
    }
  }

  private func redraw() {
    guard let visit else {
      return
    }
    window?.apply(chrome(visit.name))
  }

  private func chrome(_ name: String) -> ViewerChromeState {
    ViewerPresenter.chrome(
      name: name,
      phase: ViewerPresenter.shown(state.phase, paused: state.paused?.picture),
      mode: state.mode,
      scale: state.scale,
      showsStats: state.showsStats,
      connectingShown: state.connectingShown,
      passingNote: state.passingNote,
      fullScreen: state.fullScreen
    )
  }
}
