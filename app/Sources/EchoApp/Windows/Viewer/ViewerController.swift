import AppKit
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

  // Each drop goes one way: as files here, or as promises an app keeps until it hands them over.
  private enum Dropped {
    case files([URL])
    case promised([NSFilePromiseReceiver])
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
  /// The address of the Mac open in the window, until its visit ends, so the panel can show which one it is.
  private(set) var visiting: String?

  @ObservationIgnored private let thisMac: ThisMac
  @ObservationIgnored private let preferences: Preferences
  @ObservationIgnored private let hidden: HiddenWindows
  @ObservationIgnored private let rule: ReconnectRule
  @ObservationIgnored private let onChange: () -> Void
  @ObservationIgnored private let download: () -> Void
  @ObservationIgnored private var visit: Visit?
  // Everything one visit shows and remembers, made fresh for each, so nothing of one visit reaches the next.
  @ObservationIgnored private var state = VisitState()
  @ObservationIgnored private var window: ViewerWindow?
  @ObservationIgnored private var session: ViewerSession?
  @ObservationIgnored private var input: ViewerInput?
  @ObservationIgnored private var task: Task<Void, Never>?
  @ObservationIgnored private var delay: Task<Void, Never>?
  @ObservationIgnored private var noting: Task<Void, Never>?
  @ObservationIgnored private var still: Task<Void, Never>?
  // The wait the window shows, whose patience `still` counts down.
  @ObservationIgnored private var waited: ViewerWait?
  @ObservationIgnored private var confirmation: CheckedContinuation<Bool, Never>?
  @ObservationIgnored private var confirming = 0
  @ObservationIgnored private var visits = 0
  @ObservationIgnored private var renderer: PictureRenderer?
  // The visit's dropped files, sent on each session's link in turn, and the task that follows their reports.
  @ObservationIgnored private var transfers: Transfers?
  @ObservationIgnored private var following: Task<Void, Never>?
  @ObservationIgnored private var transferShown: Task<Void, Never>?
  // The visit just disconnected, for the moment its last copy may still arrive, if control was taken in it.
  @ObservationIgnored private var leaving: Int?

  /// Creates the controller.
  ///
  /// - Parameters:
  ///   - thisMac: This Mac's name, certificate and paired Macs.
  ///   - preferences: Whether the stats show at first, and whether system shortcuts go to the other Mac.
  ///   - hidden: Where its windows are left out of the picture this Mac shares.
  ///   - rule: When a dropped link is tried again.
  ///   - download: Opens the page Echo's update is downloaded from.
  ///   - onChange: Called after a visit moves on, so the paired Macs can be read again.
  init(
    thisMac: ThisMac,
    preferences: Preferences,
    hidden: HiddenWindows,
    rule: ReconnectRule = ReconnectRule(),
    download: @escaping () -> Void,
    onChange: @escaping () -> Void
  ) {
    self.thisMac = thisMac
    self.preferences = preferences
    self.hidden = hidden
    self.rule = rule
    self.download = download
    self.onChange = onChange
  }

  /// Opens the Mac at `address`. The visit to it under way comes to the front instead; a visit to another Mac, or one
  /// that ended, gives way, its let go going first: picking another Mac switches to it.
  func connect(to address: String, called name: String, expecting key: KeyHash?) {
    guard !address.isEmpty else {
      return
    }
    if visiting == address {
      window?.show()
      return
    }
    if visit != nil {
      disconnect()
    }
    visits += 1
    visit = Visit(serial: visits, address: address, name: name, key: key)
    visiting = address
    // A new visit starts from nothing of the last: watching, fitted, out of full screen and drawing, as a new window
    // starts seen.
    state = VisitState(showsStats: preferences.showStats)
    let (reports, report) = AsyncStream<TransferReport>.makeStream()
    let transfers = Transfers { report.yield($0) }
    self.transfers = transfers
    let input = ViewerInput(
      pasting: { await Self.paste($0, on: transfers) },
      send: { [weak self] in self?.session?.send($0) }
    )
    self.input = input
    // Unstructured: follows the visit's transfers in order; cancelled with the visit.
    following = Task { [weak self] in
      for await shown in reports {
        self?.transferred(shown)
      }
    }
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
      onDragging: { [weak self] over in self?.dragging(over: over) ?? false },
      onDragEnded: { [weak self] in self?.dragging(over: false) },
      onDrop: { [weak self] pasteboard, x, y in self?.dropped(pasteboard, x: x, y: y) },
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
    // As the window shows it: watch-only is watching, and a paused picture is controlling only while control comes
    // back with it.
    let shown = chrome(visit?.name ?? "")
    return ViewerMenuState(
      connected: shown.hasPicture,
      canControl: shown.canControl || shown.controlReturns,
      controlling: shown.chosen == .controlling,
      showsStats: state.showsStats,
      scale: state.scale
    )
  }

  /// Takes control, or gives it back, as Watch · Control shows it: one that shows watching takes control, and one
  /// that shows control coming back with a paused picture gives it back.
  func toggleControl() {
    let shown = chrome(visit?.name ?? "")
    set(shown.chosen == .watching ? .controlling : .watching)
  }

  // Control is taken only while the window shows a picture the other Mac lets this one control, so a ⌘Esc refused,
  // or pressed while reconnecting, doesn't wait to take effect later.
  private func set(_ next: ViewerMode) {
    let shown = chrome(visit?.name ?? "")
    guard shown.hasPicture, next == .watching || shown.canControl else {
      return
    }
    state.choose(next)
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
    // Its let go goes first; the visit's task keeps the link open while it leaves, then closes it.
    disconnect()
    try? await Task.sleep(for: Self.letGoGoes)
    running?.cancel()
    await running?.value
  }

  /// Ends the visit and closes its window. The let go goes first, and the session lasts a moment longer, so a copy
  /// made there still arrives.
  func disconnect() {
    // Before the Mac let this one in there is nothing to let go of or copy: the attempt stops before the no, so the
    // link goes now, and the prompt there with it, rather than staying until its time runs out or, on a switch,
    // getting in beside the next visit.
    switch state.phase {
    case .connecting, .waiting:
      task?.cancel()
    case .connected, .reconnecting, .ended:
      break
    }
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
    still?.cancel()
    following?.cancel()
    transferShown?.cancel()
    following = nil
    transfers = nil
    waited = nil
    session = nil
    visit = nil
    visiting = nil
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
      if let ask = state.choose(display: index) {
        show(ask)
      }
    case .leave, .close:
      disconnect()
    case .codesMatch:
      answer(true)
    case .codesDiffer:
      codesDiffer()
    case .retryPicture:
      // Unstructured: the session is an actor; the window asks for the picture once it shows the picture coming,
      // so a quick answer can't land before it.
      Task { [weak self, session] in
        await session?.retryPicture()
        self?.window?.askForPicture()
      }
    case .again:
      guard case .ended = state.phase else {
        return
      }
      state.again()
      visiting = visit?.address
      redraw()
      start()
    case .pairAgain:
      pairAgain()
    case .download:
      download()
    case .cancelTransfer:
      transfers?.cancel()
    }
  }

  // Files dragged over the picture light its edge while they would go there, and the note says so or why not.
  @discardableResult
  private func dragging(over: Bool) -> Bool {
    if state.dragging != over {
      state.dragging = over
      redraw()
    }
    return over && ViewerPresenter.takesDrops(chrome(visit?.name ?? ""))
  }

  // Files let go on the picture go to the other Mac, only while controlling it: promised ones once the app that
  // promised them hands them over.
  private func dropped(_ pasteboard: NSPasteboard, x: UInt16, y: UInt16) {
    dragging(over: false)
    guard let transfers, ViewerPresenter.takesDrops(chrome(visit?.name ?? "")) else {
      return
    }
    let files = DropReader.files(on: pasteboard)
    let dropped: Dropped = files.isEmpty ? .promised(DropReader.promises(on: pasteboard)) : .files(files)
    switch dropped {
    case .files(let files):
      transfers.add(FileDrop(files: files, x: x, y: y))
    case .promised(let promises) where !promises.isEmpty:
      let name = promises.first?.fileNames.first ?? ""
      state.getting = name
      redraw()
      // Unstructured: waits for the app to hand the files over, then sends them; ends on its own, within the
      // reader's patience, and acts only while this visit's transfers are the ones running.
      Task { [weak self] in
        let received = await DropReader.receive(promises)
        guard let self, self.transfers === transfers else {
          // The visit ended while the app handed them over: nothing will send them, so the copies go now.
          if let received {
            try? FileManager.default.removeItem(at: received.folder)
          }
          return
        }
        self.state.getting = nil
        guard let received else {
          self.transferred(TransferReport(name: name, count: promises.count, stage: .ended(.failed(.couldntRead))))
          return
        }
        transfers.add(
          FileDrop(files: received.files, x: x, y: y) {
            try? FileManager.default.removeItem(at: received.folder)
          }
        )
      }
    case .promised:
      break
    }
  }

  // Files or a picture copied here, sent as a paste on the visit's transfers.
  private static func paste(_ copy: ClipboardCopy, on transfers: Transfers) async -> PasteHold.Step {
    switch copy {
    case .files(let files): await transfers.paste(files)
    case .picture(let picture): await transfers.paste(picture: picture, named: ViewerWords.pastedPicture)
    case .text, .notAllowed: .missed
    }
  }

  // A transfer moved on: shown as it goes, and how it ended for a few seconds, unless another begins. A paste that
  // never reached the other Mac's clipboard, in time or late, goes again with the next ⌘V when it may land then. One
  // that landed late with a ⌘V waiting for it is pasted by that ⌘V, and shows nothing, as one in time.
  private func transferred(_ report: TransferReport) {
    state.transfer = report
    transferShown?.cancel()
    if case .ended = report.stage, report.hold?.goesAgain == true {
      input?.again()
    }
    if case .ended(let end) = report.stage, report.hold?.isLate == true, input?.latePasteEnded(end) == true {
      state.transfer = nil
      redraw()
      return
    }
    if case .ended = report.stage {
      // Unstructured: clears how the transfer ended after a moment; cancelled by the next report or the visit's end.
      transferShown = Task { [weak self] in
        guard (try? await Task.sleep(for: Motion.passingNote)) != nil, let self else {
          return
        }
        self.state.transfer = nil
        self.redraw()
      }
    }
    redraw()
  }

  // The person here said the codes differ. The connection is let go at once, as for a request withdrawn, so the prompt
  // there goes now rather than waiting out its time; a no alone would leave the link to the other Mac to end. The visit
  // goes on under a new serial, so nothing more of that connection reaches it.
  private func codesDiffer() {
    guard case .waiting(_, matched: false) = state.phase, let visit else {
      return
    }
    // Cancelled before the no is given, so the session sees it ended here.
    task?.cancel()
    task = nil
    answer(false)
    visits += 1
    self.visit = Visit(serial: visits, address: visit.address, name: visit.name, key: visit.key)
    end(.codesDiffer)
  }

  // Forgets the key this Mac pins at that address, and only that one, then opens it with no key to expect, so it asks
  // and both people compare a code: the code is the guard against a Mac that isn't the one paired. The key the visit
  // expected may be a paired Mac's at another address, found here by its name, and that pairing stays.
  private func pairAgain() {
    guard case .ended(.otherKey) = state.phase, let visit else {
      return
    }
    // Unstructured: one short change to the paired Macs, then the new visit; acts only while this visit is still the
    // one shown.
    Task { [weak self, thisMac] in
      do throws(LinkError) {
        if let key = await thisMac.store.key(at: visit.address) {
          try await thisMac.store.stopOpening(key)
        }
      } catch {
        self?.pairAgainFailed(error, visit)
        return
      }
      self?.pairAgain(visit)
    }
  }

  private func pairAgain(_ visit: Visit) {
    // The list changed even when the window has closed meanwhile.
    onChange()
    guard self.visit?.serial == visit.serial else {
      return
    }
    visits += 1
    self.visit = Visit(serial: visits, address: visit.address, name: visit.name, key: nil)
    visiting = visit.address
    state.again()
    redraw()
    start()
  }

  private func pairAgainFailed(_ error: LinkError, _ visit: Visit) {
    guard self.visit?.serial == visit.serial else {
      return
    }
    state.pairAgainFailed = error.description
    redraw()
  }

  // A visit left behind, such as one just switched from, is answered no at once: its question never takes the place of
  // the one the window shows.
  private func confirm(_ serial: Int) async -> Bool {
    guard visit?.serial == serial else {
      return false
    }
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

  // Only a question still open is answered, so a click after the other, as They Match after They Don't Match, does
  // nothing.
  private func answer(_ matched: Bool) {
    guard let confirmation else {
      return
    }
    self.confirmation = nil
    confirmation.resume(returning: matched)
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
        watched: { self?.state.watched },
        retrying: { wasIn in
          self?.state.retry(from: wasIn)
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
      transfers: transfers,
      report: { report.yield(.state($0)) }
    )
    self.session = session
    session.showStats(state.showsStats)
    session.showPicture(state.pictureVisible)
    state.startSession()
    guard let renderer else {
      end(.cantDraw)
      return nil
    }
    await session.show(with: renderer.sink)
    async let running = Self.run(session, visit, report: report) { [weak self] in
      await self?.confirm(visit.serial) ?? false
    }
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
        guard state.writesCopy(current: self.visit?.serial == visit.serial, justLeft: leaving == visit.serial) else {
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
      let (ask, clipboardNote) = state.connected(watching)
      if let ask {
        show(ask)
      }
      if clipboardNote {
        showNote(ViewerWords.clipboardNotAllowed(visit.name))
      }
      connection = watching.display == nil ? .opening(visit.address) : .idle
    }
    redraw()
  }

  private func show(_ ask: DisplayAsk) {
    if ask.newSession {
      window?.newSession()
    }
    window?.show(display: ask.display)
    if ask.actualSize {
      window?.show(scale: .actual)
    }
  }

  private func end(_ ending: ViewerEnding) {
    state.end(ending)
    connection = .idle
    visiting = nil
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
    countDown(ViewerWait(ViewerPresenter.shown(state.phase, paused: state.paused?.picture)))
    window?.apply(chrome(visit.name))
  }

  // Counts a wait's patience down from when it begins, so the window says what to check once it has lasted; a new
  // wait, or none, starts again.
  private func countDown(_ wait: ViewerWait?) {
    guard wait != waited else {
      return
    }
    waited = wait
    still?.cancel()
    state.stillWaiting = false
    guard let wait else {
      return
    }
    // Unstructured: says a wait has lasted, once; cancelled when the wait changes or the visit ends.
    still = Task { [weak self] in
      guard (try? await Task.sleep(for: wait.patience)) != nil, let self else {
        return
      }
      self.state.stillWaiting = true
      self.redraw()
    }
  }

  private func chrome(_ name: String) -> ViewerChromeState {
    ViewerPresenter.files(
      shown(name),
      dragging: state.dragging,
      getting: state.getting,
      transfer: state.transfer,
      control: state.watched?.control ?? .allowed
    )
  }

  private func shown(_ name: String) -> ViewerChromeState {
    ViewerPresenter.chrome(
      name: name,
      thisMac: thisMac.name,
      phase: ViewerPresenter.shown(state.phase, paused: state.paused?.picture),
      mode: state.chosen,
      scale: state.scale,
      showsStats: state.showsStats,
      connectingShown: state.connectingShown,
      stillWaiting: state.stillWaiting,
      passingNote: state.passingNote,
      pairAgainFailed: state.pairAgainFailed,
      fullScreen: state.fullScreen
    )
  }
}
