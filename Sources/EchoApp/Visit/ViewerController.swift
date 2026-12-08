import AppKit
import EchoHost
import EchoLink
import EchoUI
import EchoViewer
import EchoWire
import Foundation
import Observation

/// Opening another Mac: one visit at a time, on the main window's card from the first moment. While pairing, both
/// people compare the code: the person at the other Mac allows, and the person here says the codes match, so a Mac in
/// the middle can never be pinned. A link that drops after the Mac let this one in is tried again under
/// ``ReconnectRule``, with the last picture paused.
@Observable
final class ViewerController {
  // A last copy made there arrives after the let go a disconnect sends, within this.
  private static let lastCopy = Duration.milliseconds(500)
  // A copy that came by itself as the visit was left is let finish within this from leaving: the most that comes by
  // itself, 32 MiB, at the 1.1 MB/s measured over the internet.
  private static let lastFetch = Duration.seconds(30)
  // Long enough for a let go already handed over to leave the Mac before the link closes.
  private static let letGoGoes = Duration.milliseconds(100)

  private enum Update {
    case state(ViewerState)
    case copied(ClipboardText)
    case offered(FilesOffered, Fetches.Session)
    case dragged(DragOffered, Fetches.Session)
  }

  private struct Visit {
    // Which visit it is, so a session's last updates never reach the next one.
    let serial: Int
    let address: String
    let name: String
    let key: KeyHash?

    // The Mac, by what stays the same wherever a look finds it.
    var choiceID: String {
      ListedMac.choiceID(key: key, address: address)
    }
  }

  /// Where opening a Mac has got to, for the menu bar.
  private(set) var connection = Connection.idle
  /// The address of the Mac open in the window, until its visit ends, so the panel can show which one it is.
  private(set) var visiting: String?
  /// Visits left, still ending.
  private(set) var drainingVisits = 0
  /// Whether Echo is closing for an update, so no visit starts and the window's controls do nothing.
  var isClosing = false
  /// The visit as the main window shows it, until it is closed or left.
  private(set) var shown: VisitShown?

  @ObservationIgnored private let thisMac: ThisMac
  @ObservationIgnored private let preferences: Preferences
  @ObservationIgnored private let rule: ReconnectRule
  @ObservationIgnored private let arriving: () -> ArrivalFolder
  @ObservationIgnored private let dial: ViewerSession.Dial
  @ObservationIgnored private let onChange: () -> Void
  @ObservationIgnored private let download: () -> Void
  @ObservationIgnored private let present: () -> Void
  @ObservationIgnored private var visit: Visit?
  // Everything one visit shows and remembers, made fresh for each, so nothing of one visit reaches the next.
  @ObservationIgnored private var state = VisitState()
  // The picture and what sits on it, on the main window's card, which every visit uses in turn.
  @ObservationIgnored private let pane: PicturePane
  // The visit's way to the picture's layer, shut as the visit ends.
  @ObservationIgnored private var gate: PictureGate?
  // Whether the sidebar or the switch prompt is over the picture, or the window is changing Space.
  @ObservationIgnored private var covered = false
  // Whether the window is key, where the person reads the transfer card.
  @ObservationIgnored private var isKey = false
  // Bumped by a click on the picture while watching, so Control bounces once.
  @ObservationIgnored private var pulse = 0
  @ObservationIgnored private var session: ViewerSession?
  @ObservationIgnored private(set) var input: ViewerInput?
  @ObservationIgnored private var task: Task<Void, Never>?
  @ObservationIgnored private var delay: Task<Void, Never>?
  @ObservationIgnored private var noting: Task<Void, Never>?
  @ObservationIgnored private var still: Task<Void, Never>?
  // The wait the window shows, whose patience `still` counts down.
  @ObservationIgnored private var waited: ViewerWait?
  @ObservationIgnored private let question = CodeQuestion()
  @ObservationIgnored private var visits = 0
  // Counts each Mac opened, which a visit's input belongs to, as a visit keeps its input when paired again.
  @ObservationIgnored private var connects = 0
  @ObservationIgnored private var renderer: PictureRenderer?
  // The visit's files: dropped, pasted and how each transfer goes.
  @ObservationIgnored private(set) var files: VisitFiles?
  // The visit just disconnected, for the moment its last copy may still arrive, if control was taken in it.
  @ObservationIgnored private var leaving: Int?
  // A visit says the control shortcut and routes keys by it, and names both Macs as the person named them, so a new
  // shortcut or name is drawn and routed at once.
  @ObservationIgnored private var shortcutFollowing: Following?
  #if DEBUG
    /// Where a debug build dials every visit instead, if anywhere.
    @ObservationIgnored var relay: Relay?
    // The stall the Debug menu makes on the links dialled so far, and the end of the hold under way.
    @ObservationIgnored private let fault = LinkFault()
    @ObservationIgnored private var holding: Task<Void, Never>?
  #endif

  /// Creates the controller.
  ///
  /// - Parameters:
  ///   - thisMac: This Mac's name, certificate and paired Macs.
  ///   - preferences: Whether the stats show at first, and whether system shortcuts go to the other Mac.
  ///   - pane: The picture and what sits on it, which every visit uses in turn.
  ///   - rule: When a dropped link is tried again.
  ///   - arriving: A folder for one visit's brought files, where they arrive and are kept.
  ///   - dial: How each link is reached: Echo's port at the Mac's address, unless a test says otherwise.
  ///   - present: Brings the main window forward, where a visit shows.
  ///   - download: Checks for the newer Echo in the main window, or opens the page it is downloaded from.
  ///   - onChange: Called after a visit moves on, so the paired Macs can be read again.
  init(
    thisMac: ThisMac,
    preferences: Preferences,
    pane: PicturePane,
    rule: ReconnectRule = ReconnectRule(),
    arriving: @escaping () -> ArrivalFolder = { .refusing },
    dial: @escaping ViewerSession.Dial = ViewerSession.dialDirectly,
    present: @escaping () -> Void,
    download: @escaping () -> Void,
    onChange: @escaping () -> Void
  ) {
    self.thisMac = thisMac
    self.preferences = preferences
    self.pane = pane
    self.rule = rule
    self.arriving = arriving
    self.dial = dial
    self.present = present
    self.download = download
    self.onChange = onChange
    pane.events = PaneEvents(
      resized: { [weak self] in self?.session?.resize($0) },
      event: { [weak self] in self?.send($0) },
      dragging: { [weak self] over in self?.files?.drag(over: over) ?? false },
      dragEnded: { [weak self] in self?.files?.drag(over: false) },
      dropped: { [weak self] pasteboard, x, y in self?.files?.drop(pasteboard, x: x, y: y) },
      watchingInput: { [weak self] in
        self?.pulse += 1
        self?.redraw()
      }
    )
    shortcutFollowing = follow { [preferences] in
      (preferences.controlShortcut, preferences.looks)
    } apply: { [weak self] _ in
      self?.redraw()
    }
  }

  /// Opens the Mac at `address`. The visit to it under way, wherever a look found it, comes to the front instead; a
  /// visit to another Mac, or one that ended, gives way, its let go going first: picking another Mac switches to it.
  func connect(to address: String, called name: String, expecting key: KeyHash?) {
    guard !address.isEmpty else {
      return
    }
    guard !isClosing else { return }
    if let visit, visiting != nil,
      visiting == address || visit.choiceID == ListedMac.choiceID(key: key, address: address)
    {
      present()
      return
    }
    if visit != nil {
      disconnect()
    }
    visits += 1
    visit = Visit(serial: visits, address: address, name: name, key: key)
    visiting = address
    // A new visit starts from nothing of the last: watching, fitted and drawing.
    state = VisitState(showsStats: preferences.showStats)
    beginFiles(for: visits)
    pulse = 0
    present()
    renderer = PictureRenderer(layer: pane.metalLayer)
    beginPane()
    redraw()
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
    guard visit != nil else {
      return ViewerMenuState(connected: false, canControl: false, controlling: false, showsStats: false, scale: .fit)
    }
    // As the window shows it: watch-only is watching, and a paused picture is controlling only while control comes
    // back with it.
    let shown = current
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
    let shown = current
    set(shown.chosen == .watching ? .controlling : .watching)
  }

  // Control is taken only while the window shows a picture the other Mac lets this one control, so a control shortcut
  // refused, or pressed while reconnecting, doesn't wait to take effect later.
  private func set(_ next: ViewerMode) {
    let shown = current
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
    pane.show(scale: scale)
    redraw()
  }

  /// Whether the sidebar or the switch prompt is over the picture, or the window is changing Space: nothing goes to the
  /// other Mac meanwhile.
  ///
  /// - Parameter covered: Whether something is over the picture.
  func cover(_ covered: Bool) {
    self.covered = covered
    files?.covered = covered
    pane.cover(covered)
  }

  /// Whether the window is key: how a transfer or a fetch ended stays on the card until the person is back to read it.
  ///
  /// - Parameter isKey: Whether it is key.
  func keyChanged(_ isKey: Bool) {
    self.isKey = isKey
    files?.isKey = isKey
  }

  /// Whether the window can be seen: minimised or wholly covered, the picture pauses.
  ///
  /// - Parameter visible: Whether it can be seen.
  func showPicture(_ visible: Bool) {
    state.pictureVisible = visible
    session?.showPicture(visible)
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

  /// Ends the visit, and the main window shows the Mac's page again. The let go goes first, and the session lasts a
  /// moment longer, so a copy made there still arrives.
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
    pane.endDrag()
    input?.input(.letGo(LetGo()))
    answer(false)
    leaving = state.tookControl ? visit?.serial : nil
    drain(files, session: task, left: leaving)
    self.task = nil
    delay?.cancel()
    noting?.cancel()
    still?.cancel()
    files?.end()
    files = nil
    waited = nil
    endPane()
    session = nil
    visit = nil
    visiting = nil
    renderer = nil
    shown = nil
    // Nothing of the visit stays for the View menu or a scale chosen after it.
    state = VisitState(showsStats: preferences.showStats)
    connection = .idle
    onChange()
  }

  // A visit's files, what it brings here and its input, made fresh for it, so a visit opened again or paired again
  // never sends on a closed queue, and what one brings lands only while it is the visit shown. Input reaches only the
  // files it was made with, so a late send from one left behind never reaches the next.
  private func beginFiles(for serial: Int) {
    let bringing = Bringing(folder: arriving()) { [weak self] files, since in
      await self?.place(files, since: since, from: serial) ?? false
    }
    let files = VisitFiles(
      takesDrops: { [weak self] in self.map { ViewerPresenter.takesDrops($0.current) } ?? false },
      bringing: bringing,
      changed: { [weak self] in self?.redraw() }
    )
    files.covered = covered
    files.isKey = isKey
    self.files = files
    connects += 1
    let opened = connects
    let input = ViewerInput(
      pasting: { [transfers = files.transfers] in await VisitFiles.paste($0, on: transfers) },
      send: { [weak self, fetches = files.fetches] message in
        guard let self, self.connects == opened else {
          return
        }
        if case .letGo = message {
          fetches.letGo(since: self.input?.count ?? 0)
        }
        self.session?.send(message)
      }
    )
    files.input = input
    self.input = input
  }

  // The ended visit's files give way to fresh ones as it is opened again, its brought files kept until its last fetch
  // is done, as when a visit is left.
  private func renewFiles(for serial: Int) {
    files?.end()
    drain(files, session: nil, left: nil)
    beginFiles(for: serial)
  }

  // Lets the files of a visit left go once a copy that came by itself as it was left has come, then its session, then
  // what it brought, so a late copy still lands.
  private func drain(_ files: VisitFiles?, session task: Task<Void, Never>?, left: Int?) {
    let (fetches, folder) = (files?.fetches, files?.folder)
    fetches?.leave()
    drainingVisits += 1
    // Unstructured: the old session ends a moment later, or once a copy that came by itself has come; a new visit
    // doesn't wait for it.
    Task { [weak self] in
      try? await Task.sleep(for: Self.lastCopy)
      await withTaskGroup(of: Void.self) { group in
        group.addTask { await fetches?.settled() }
        group.addTask { try? await Task.sleep(for: Self.lastFetch - Self.lastCopy) }
        await group.next()
        group.cancelAll()
      }
      task?.cancel()
      await task?.value
      folder?.clear()
      self?.drainingVisits -= 1
      if let left, self?.leaving == left {
        self?.leaving = nil
      }
    }
  }

  // A visit shows on the pane through a gate of its own, so no session still winding down draws there later.
  private func beginPane() {
    guard let input else {
      return
    }
    gate = PictureGate()
    pane.begin(input)
    // The pane forgets what covered the last visit's picture; whatever covers the window's still covers this one.
    pane.cover(covered)
  }

  // The picture stops: it is no longer wanted from the other Mac, its gate shuts before the pane forgets it, and the
  // window goes back into the picture this Mac shares.
  private func endPane() {
    session?.showPicture(false)
    gate?.shut()
    gate = nil
    pane.end()
  }

  /// Does what the person asks of the visit: on its header, its messages, or the picture.
  ///
  /// - Parameter event: What they did.
  func send(_ event: ViewerEvent) {
    guard !isClosing else { return }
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
        self?.pane.askForPicture()
      }
    case .again:
      guard case .ended = state.phase else {
        return
      }
      state.again()
      visiting = visit?.address
      renewFiles(for: visit?.serial ?? visits)
      beginPane()
      redraw()
      start()
    case .pairAgain:
      pairAgain()
    case .download:
      download()
    case .cancelTransfer:
      files?.cancel()
    case .bringFiles:
      files?.bring(since: input?.count ?? 0)
    }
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
    renewFiles(for: visits)
    beginPane()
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
    return await question.ask()
  }

  // The question open is answered; They Match shows the codes matched while the other Mac lets this one in.
  private func answer(_ matched: Bool) {
    guard question.answer(matched), matched, case .waiting(let code, _) = state.phase else {
      return
    }
    state.phase = .waiting(code, matched: true)
    redraw()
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
        attempt: { await self?.attempt(visit, over: $0) },
        watched: { self?.state.watched },
        pausing: { wasIn in
          self?.state.retry(from: wasIn)
          self?.redraw()
        }
      )
      if let ending, let self, self.visit?.serial == visit.serial {
        self.end(ending)
      }
    }
  }

  // One session, from its link to its end, on the standby the last one handed over if it did; nil when the visit was
  // cancelled meanwhile.
  private func attempt(_ visit: Visit, over standby: Link?) async -> SessionEnd? {
    let (updates, report) = AsyncStream<Update>.makeStream()
    let session = ViewerSession(
      identity: thisMac.identity,
      name: macs.thisMac,
      store: thisMac.store,
      copied: { report.yield(.copied($0)) },
      offered: { report.yield(.offered($0, $1)) },
      dragged: { report.yield(.dragged($0, $1)) },
      transfers: files?.transfers,
      fetches: files?.fetches,
      dial: dialling,
      report: { report.yield(.state($0)) }
    )
    // Kept for the visit's whole attempt, so an offer that comes as it is left still reaches its fetches.
    let fetches = files?.fetches
    self.session = session
    session.showStats(state.showsStats)
    session.showPicture(state.pictureVisible)
    state.startSession()
    guard let renderer, let gate else {
      standby?.discard()
      end(.cantDraw)
      return nil
    }
    // A gate of the session's own, within the visit's, shut as it ends: a session a standby took over from never draws
    // over the picture of the one after it.
    let sessionGate = PictureGate(within: gate)
    defer { sessionGate.shut() }
    await session.show(with: sessionGate.sink(renderer))
    async let running = Self.run(session, visit, over: standby, report: report) { [weak self] in
      await self?.confirm(visit.serial) ?? false
    }
    for await update in updates {
      switch update {
      case .state(let reported):
        guard self.visit?.serial == visit.serial else {
          continue
        }
        apply(reported, visit)
      case .copied(let text):
        guard state.writesCopy(current: self.visit?.serial == visit.serial, justLeft: leaving == visit.serial) else {
          continue
        }
        input?.write(text)
      case .offered(let offered, let session):
        let writes = state.writesCopy(current: self.visit?.serial == visit.serial, justLeft: leaving == visit.serial)
        fetches?.offer(offered, from: session, writes: writes)
      case .dragged(let drag, let session):
        // A drag is the person's act under the press they still hold, so it goes only to the visit on screen.
        guard self.visit?.serial == visit.serial, let fetches else {
          continue
        }
        pane.drag(drag) { delivery in fetches.fetch(drag: drag, from: session, delivery: delivery) }
      }
    }
    let end = await running
    guard !Task.isCancelled else {
      if case .handedOver(let next, _) = end {
        next.discard()
      }
      return nil
    }
    return end
  }

  private nonisolated static func run(
    _ session: ViewerSession,
    _ visit: Visit,
    over standby: Link?,
    report: AsyncStream<Update>.Continuation,
    confirm: @escaping @Sendable () async -> Bool
  ) async -> SessionEnd {
    defer { report.finish() }
    return await session.connect(to: visit.address, called: visit.name, expecting: visit.key, over: standby) { _ in
      await confirm()
    }
  }

  private func apply(_ update: ViewerState, _ visit: Visit) {
    switch update {
    case .connecting:
      if case .reconnecting = state.phase {
        return
      }
      state.phase = .connecting
    case .comparing(let code):
      state.phase = .waiting(code, matched: false)
    case .connected(let watching):
      let wasOnStage = state.onStage
      let (ask, notes) = state.connected(watching)
      if state.onStage, !wasOnStage {
        preferences.lastOpened[ListedMac.choiceID(key: visit.key, address: visit.address)] = .now
      }
      if let ask {
        show(ask)
      }
      if notes.clipboard {
        showNote(ViewerWords.clipboardNotAllowed(macs.name))
      }
      if notes.files {
        showNote(ViewerWords.filesUnreadable(macs.name))
      }
    }
    redraw()
  }

  private func show(_ ask: DisplayAsk) {
    if ask.newSession {
      pane.newSession()
    }
    pane.show(display: ask.display)
    if ask.actualSize {
      pane.show(scale: .actual)
    }
  }

  private func end(_ ending: ViewerEnding) {
    files?.close()
    endPane()
    state.end(ending)
    visiting = nil
    redraw()
    onChange()
  }

  // How each link is reached: as the controller was made to, or in a debug build through the relay if one is named,
  // each link open to the Debug menu's hold.
  private var dialling: ViewerSession.Dial {
    #if DEBUG
      return {
        [fault, dial = relay?.dial ?? dial] address, name, identity, key, limit async throws(LinkError) in
        try await dial(address, name, identity, key, limit)
          .held(by: fault)
      }
    #else
      return dial
    #endif
  }

  #if DEBUG
    /// Holds the links dialled so far for a while: nothing goes either way on them meanwhile, and a standby dialled
    /// during the hold connects as on a stalled path. A new hold replaces the one under way.
    ///
    /// - Parameter duration: How long.
    func holdLink(for duration: Duration) {
      holding?.cancel()
      fault.hold()
      // Unstructured: the hold lasts its time, then lets the links go on; a newer hold cancels it and ends instead.
      holding = Task { [fault] in
        guard (try? await Task.sleep(for: duration)) != nil else {
          return
        }
        fault.release()
      }
    }
  #endif

  // What came from the other Mac goes on this Mac's clipboard only from the visit it came in, or the one just left,
  // while that visit may write there, and only when nothing was copied here since the clipboard read `since`.
  private func place(_ files: ClipboardFiles, since: Int, from serial: Int) -> Bool {
    let writes = state.writesCopy(current: visit?.serial == serial, justLeft: leaving == serial)
    guard writes, let input, input.count == since else {
      return false
    }
    return input.write(files)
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
    connection = state.isOpening ? .opening(visit.address) : .idle
    let drawn = current
    pane.apply(drawn)
    let next = VisitShown(
      address: visit.address,
      choiceID: visit.choiceID,
      serial: visit.serial,
      chrome: drawn,
      letIn: state.watched != nil,
      ended: state.isEnded,
      onStage: state.onStage,
      pulse: pulse
    )
    if next != shown {
      shown = next
    }
  }

  // Counts a wait down from when it begins, so the window says Reconnecting over the picture once a reconnect has
  // lasted, and what to check once any wait has; a new wait, or none, starts again.
  private func countDown(_ wait: ViewerWait?) {
    guard wait != waited else {
      return
    }
    waited = wait
    still?.cancel()
    state.reconnectingShown = false
    state.stillWaiting = false
    guard let wait else {
      return
    }
    // Unstructured: says a wait has lasted, at each mark once; cancelled when the wait changes or the visit ends.
    still = Task { [weak self] in
      if let chip = wait.reconnectingAfter {
        guard (try? await Task.sleep(for: chip)) != nil, let self else {
          return
        }
        self.state.reconnectingShown = true
        self.redraw()
      }
      guard (try? await Task.sleep(for: wait.patience - (wait.reconnectingAfter ?? .zero))) != nil, let self else {
        return
      }
      self.state.stillWaiting = true
      self.redraw()
    }
  }

  // What the visit shows now, its files drawn in.
  private var current: ViewerChromeState {
    ViewerPresenter.files(
      shown(macs),
      dragging: files?.dragging ?? false,
      getting: files?.getting,
      transfer: files?.transfer,
      fetch: files?.fetch,
      fetchFirst: files?.fetchFirst ?? false,
      control: state.watched?.control ?? .allowed
    )
  }

  // The visit's two Macs as the person named them, the other by what stays the same wherever a look finds it.
  private var macs: VisitMacs {
    VisitMacs(own: visit?.name ?? "", id: visit?.choiceID ?? "", thisMac: thisMac.name, looks: preferences.looks)
  }

  private func shown(_ macs: VisitMacs) -> ViewerChromeState {
    ViewerPresenter.chrome(
      macs: macs,
      phase: ViewerPresenter.shown(state.phase, paused: state.paused?.picture),
      mode: state.chosen,
      scale: state.scale,
      showsStats: state.showsStats,
      connectingShown: state.connectingShown,
      reconnectingShown: state.reconnectingShown,
      stillWaiting: state.stillWaiting,
      passingNote: state.passingNote,
      pairAgainFailed: state.pairAgainFailed,
      shortcut: preferences.controlShortcut
    )
  }
}
