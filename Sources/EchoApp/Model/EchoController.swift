import AppKit
import EchoHost
import EchoLink
import EchoUI
import EchoViewer
import Observation

/// The app's one `@Observable` model: it shares this Mac and opens others as the menu bar, Setup, Settings, the prompt
/// and the banner ask, and holds what each of them draws.
@Observable
final class EchoController {
  private static let probesAtOnce = 4

  private(set) var sharing = false
  // Services still winding down after sharing was switched off, whose sessions may still post until they end.
  private var stopsUnderway = 0

  /// Whether Echo's own windows must drop posted input: while sharing, and until every session of a service switched
  /// off has withdrawn its input.
  var guarding: Bool {
    Self.guarding(sharing: sharing, stopsUnderway: stopsUnderway)
  }

  /// Whether Echo's own windows must drop posted input.
  ///
  /// - Parameters:
  ///   - sharing: Whether this Mac is shared.
  ///   - stopsUnderway: Services switched off whose sessions may still post until they end.
  /// - Returns: Whether posted input is dropped.
  static func guarding(sharing: Bool, stopsUnderway: Int) -> Bool {
    sharing || stopsUnderway > 0
  }
  private(set) var host = HostState()
  /// The paired Macs, the Macs found in the last look and what each answered, and which of them are one Mac.
  private(set) var directory = MacDirectory()
  private(set) var failure: Problem?
  /// What went wrong, else that the Macs paired before must pair again.
  var problem: Problem? {
    failure ?? (preferences.pairAgain ? .pairAgain : nil) ?? (preferences.listLost ? .listLost : nil)
  }
  private(set) var prompt = PromptChoice()
  /// Whether Echo is opening a new copy of itself, so Reopen isn't asked twice.
  private(set) var reopening = false
  // Whether Echo is closed to sessions for an update, until it opens again or quits.
  private var closedForUpdate = false

  /// Whether Echo is closed to sessions: reopening, or closed for an update.
  var isClosed: Bool {
    reopening || closedForUpdate
  }
  /// Whether a look is under way.
  private(set) var isLooking = false
  /// When the Mac using this one came in.
  private(set) var personSince: Date?
  /// When the Mac asking now began to ask.
  private(set) var requestSince: Date?

  @ObservationIgnored private let thisMac: ThisMac?
  @ObservationIgnored private let tailnet: Tailnet
  @ObservationIgnored private let nearby: Nearby
  @ObservationIgnored private let preferences: Preferences
  // The main window while it shows a visit, and the drop's panel, which the picture this Mac shares leaves out.
  @ObservationIgnored private let hidden: HiddenWindows
  /// The one way Echo's own posted events reach its windows: a drop of files the viewer let go here, while it runs.
  @ObservationIgnored let opening = DropOpening()
  // Where files another Mac drops arrive, and where they stay once handed over.
  @ObservationIgnored private let arrivals: URL
  @ObservationIgnored private let kept: URL
  @ObservationIgnored private var looking: Task<Void, Never>?
  @ObservationIgnored private var service: HostService?
  @ObservationIgnored private var sharingTask: Task<Void, Never>?
  @ObservationIgnored private(set) var viewer: ViewerController?

  /// This Mac's name, as other Macs see it: the one the person chose, else its own.
  var name: String {
    preferences.looks.thisMac.shownName(own: ownName)
  }

  /// This Mac's own name, which the person's choice takes the place of.
  var ownName: String {
    thisMac?.name ?? ""
  }

  /// The names and icons the person chose.
  var looks: MacLooks {
    preferences.looks
  }

  /// Whether a look for the other Macs can find any: not without this Mac's key.
  var canLook: Bool {
    thisMac != nil
  }

  /// The paired Macs.
  var macs: [PairedMac] {
    directory.paired
  }

  /// The Macs found that this one neither opens nor lets in as paired, for Settings.
  var otherMacs: [ListedMac] {
    directory.unpaired
  }

  /// What the menu bar panel draws.
  var panel: PanelState {
    panel(looks: preferences.looks)
  }

  /// What the menu bar panel draws, with the names and icons given, as while the main window shows a name being typed.
  ///
  /// - Parameter looks: The names and icons to show.
  /// - Returns: The panel.
  func panel(looks: MacLooks) -> PanelState {
    PanelPresenter.state(
      sharing: sharing,
      host: host,
      since: personSince,
      macs: directory.listed,
      connection: viewer?.connection ?? .idle,
      problem: problem,
      looking: isLooking,
      visiting: viewer?.visiting,
      looks: looks,
      now: .now
    )
  }

  /// What the menu bar glyph shows.
  var glyph: GlyphState {
    PanelPresenter.glyph(sharing: sharing, host: host, connection: viewer?.connection ?? .idle)
  }

  /// Creates the model, and starts sharing when the person left it on.
  ///
  /// - Parameters:
  ///   - thisMac: This Mac's name, key and paired Macs, or why they couldn't be read.
  ///   - tailnet: The Macs on the person's tailnet.
  ///   - nearby: The Macs on this network.
  ///   - preferences: What the person chose.
  ///   - hidden: The windows the picture this Mac shares leaves out.
  ///   - makeViewer: Makes what opens the other Macs, once this Mac's identity is read, with what it calls after a
  ///     visit moves on.
  ///   - arrivals: Where files another Mac drops arrive; what a session left there goes now.
  ///   - kept: Where files another Mac dropped stay once handed over; those past their time go now.
  init(
    thisMac: Result<ThisMac, LinkError>,
    tailnet: Tailnet,
    nearby: Nearby,
    preferences: Preferences,
    hidden: HiddenWindows,
    makeViewer: (ThisMac, _ onChange: @escaping () -> Void) -> ViewerController,
    arrivals: URL,
    kept: URL
  ) {
    self.arrivals = arrivals
    self.kept = kept
    HostService.clearArrivals(arrivals, kept: kept)
    self.nearby = nearby
    self.tailnet = tailnet
    self.preferences = preferences
    self.hidden = hidden
    switch thisMac {
    case .success(let thisMac):
      self.thisMac = thisMac
      viewer = makeViewer(thisMac) { [weak self] in
        // Unstructured: reads the paired Macs again after a connection moved on.
        Task { await self?.refreshMacs() }
      }
      // Set at launch: a lost list is left as it was, so each launch says it again until the person has heard.
      switch PairAgain.starts(keyMoved: thisMac.keyMoved, loss: thisMac.store.loss) {
      case .pairAgain?:
        preferences.pairAgain = true
        // Unstructured: a list signed with the old key is no use to the new one, so it is let go at once.
        Task { await thisMac.store.acceptLoss() }
      case .listLost?:
        preferences.listLost = true
      default:
        break
      }
      // Unstructured: reads the saved list once, at launch.
      Task { await refreshMacs() }
    case .failure(let error):
      self.thisMac = nil
      failure = .link(error)
    }
    if preferences.shareThisMac {
      startSharing()
    }
  }

  /// Does what the person asked. While Echo is closed, nothing that would let a session start goes through: sharing
  /// switched on is kept as their choice, which applies once Echo opens again, and a Mac asking isn't let in.
  ///
  /// - Parameter action: What they asked.
  func send(_ action: EchoAction) {
    switch action {
    case .share(let on):
      // Without this Mac's key nothing can be shared, and saying so stays.
      if thisMac != nil {
        failure = nil
      }
      preferences.shareThisMac = on
      if !on {
        stopSharing()
      } else if isClosed {
        // Shown as the person set it, and started once Echo opens again; without this Mac's key nothing can be.
        sharing = thisMac != nil
      } else {
        startSharing()
      }
    case .letControl(let on):
      prompt.control = on
    case .remember(let on):
      prompt.remember = on
    case .allow(let code):
      guard !isClosed else { return }
      let prompt = prompt
      tell { await $0.decide(true, code: code, control: prompt.control, remember: prompt.remember) }
    case .decline(let code):
      tell { await $0.decide(false, code: code, control: false, remember: false) }
    case .endSession:
      tell { await $0.stopSession() }
    case .forget(let id):
      failure = nil
      forget(id)
    case .forgetOpened(let id):
      failure = nil
      forgetOpened(id)
    case .keepLook(let look, let id):
      preferences.looks.keep(look, for: id)
    case .keepThisMacLook(let look):
      let was = name
      preferences.looks.thisMac = look
      if name != was {
        // The name read as the call is made, so of two quick renames the last always wins.
        tell { await $0.rename(self.name) }
      }
    case .pairAgainSeen:
      preferences.pairAgain = false
      preferences.listLost = false
      // Unstructured: the person has heard, so later launches stop saying it.
      Task { await thisMac?.store.acceptLoss() }
    }
  }

  private func startSharing() {
    guard let thisMac, service == nil else {
      return
    }
    let (states, report) = AsyncStream<HostState>.makeStream()
    let service = HostService(
      identity: thisMac.identity,
      name: name,
      store: thisMac.store,
      advert: thisMac.advert(as: name),
      hidden: hidden,
      opening: opening,
      arrivals: arrivals,
      kept: kept
    ) {
      report.yield($0)
    }
    let previous = sharingTask
    self.service = service
    sharing = true
    // Unstructured: sharing lasts until the person turns it off, which cancels it. It starts listening only once the
    // previous listener has let go of the port.
    sharingTask = Task {
      await previous?.value
      await withDiscardingTaskGroup { group in
        group.addTask {
          do throws(LinkError) {
            try await service.run()
          } catch {
            report.yield(HostState())
            report.finish()
            if error != .closed {
              await MainActor.run { self.failure = .link(error) }
            }
          }
        }
        for await state in states where self.service === service {
          if state.request != host.request {
            prompt = PromptChoice(control: preferences.newMacsControl)
            requestSince = state.request == nil ? nil : .now
          }
          if state.viewerKey != host.viewerKey {
            personSince = state.viewer == nil ? nil : .now
          }
          host = state
          if let problem = state.problem {
            failure = .link(problem)
          }
          await refreshMacs()
        }
      }
      if self.service === service {
        // Closing stops this copy listening but not the person's choice: the switch stays as they set it.
        if isClosed {
          self.service = nil
          host = HostState()
        } else {
          stopSharing()
        }
      }
    }
  }

  /// Before Echo quits: the Mac using this one is told the session ended and its held keys are let go, and a visit
  /// open here lets go too, so quitting never leaves a key down on either Mac.
  func prepareToQuit() async {
    async let visit: Void? = viewer?.leave()
    async let shared: Void? = service?.stop()
    _ = await (visit, shared)
  }

  /// Whether no session is open here or from here, none is asked for or winding down, and Echo isn't closed: what an
  /// update waits for before it closes Echo to new sessions. Observable.
  var isIdle: Bool {
    Self.isIdle(
      closed: isClosed,
      stopsUnderway: stopsUnderway,
      host: host,
      visiting: viewer?.visiting != nil,
      drainingVisits: viewer?.drainingVisits ?? 0
    )
  }

  /// Whether Echo is idle enough for an update to close it.
  ///
  /// - Parameters:
  ///   - closed: Whether Echo is reopening, or already closed for an update.
  ///   - stopsUnderway: Services switched off whose sessions may still post until they end.
  ///   - host: The session this Mac shares, and the Mac asking for one.
  ///   - visiting: Whether this Mac shows another.
  ///   - drainingVisits: Visits that ended and still let go of their session.
  /// - Returns: Whether it is idle.
  static func isIdle(
    closed: Bool,
    stopsUnderway: Int,
    host: HostState,
    visiting: Bool,
    drainingVisits: Int
  ) -> Bool {
    !closed && stopsUnderway == 0 && host.viewer == nil && host.request == nil && !visiting && drainingVisits == 0
  }

  /// Closes Echo to new sessions for an update, while it is idle: no Mac may open this one, nor this one another,
  /// until ``resumeAfterUpdate()``, and sharing stops listening so the new version can.
  ///
  /// - Returns: Whether it closed, or when to ask again.
  func closeIfIdle() async -> IdleAnswer {
    let service = service
    return await Self.close(
      idle: isIdle,
      shut: { self.shutForUpdate($0) },
      sharing: { await service?.closeIfIdle() ?? .closed },
      letGo: letGoForReopen
    )
  }

  /// Closes Echo for an update: shut before sharing is asked, so nothing starts while it answers; open again when
  /// sharing isn't idle yet; and let go once it is.
  ///
  /// - Parameters:
  ///   - idle: Whether Echo is idle (``isIdle``).
  ///   - shut: Shuts Echo to sessions, or opens it again.
  ///   - sharing: Closes sharing if it is idle, or says when to ask again.
  ///   - letGo: Lets go of what this copy holds, so the new version can take it.
  /// - Returns: Whether it closed, or when to ask again.
  static func close(
    idle: Bool,
    shut: (Bool) -> Void,
    sharing: () async -> IdleAnswer,
    letGo: () async -> Void
  ) async -> IdleAnswer {
    guard idle else {
      return .retry(after: .zero)
    }
    shut(true)
    let answer = await sharing()
    guard answer == .closed else {
      shut(false)
      return answer
    }
    await letGo()
    return .closed
  }

  private func shutForUpdate(_ shut: Bool) {
    closedForUpdate = shut
    viewer?.isClosing = shut
  }

  /// Reopen was clicked: until it opens or fails, it isn't asked again.
  func beginReopen() {
    reopening = true
  }

  /// Reopen couldn't open the new copy: sharing comes back as the person left it, and the panel says what happened.
  func reopenFailed() {
    reopening = false
    resumeSharing()
    failure = .reopenFailed
  }

  /// An update that closed Echo didn't install: sessions open again, and sharing comes back as the person left it.
  func resumeAfterUpdate() {
    shutForUpdate(false)
    resumeSharing()
  }

  // Sharing as the person left it: started when it's on and nothing still holds the port, else shown off.
  private func resumeSharing() {
    if preferences.shareThisMac {
      startSharing()
    } else {
      sharing = false
    }
  }

  /// Before a new copy opens: as before quitting, and this copy stops listening too, so the new one can, with
  /// sharing as the person left it.
  func letGoForReopen() async {
    let stopping = service
    await prepareToQuit()
    let task = sharingTask
    task?.cancel()
    await task?.value
    // Only the service this stopped: one started meanwhile, after a failed Reopen, stays.
    if service === stopping {
      service = nil
    }
    // Reopen failed, or the update was called off, while this was still letting go: sharing comes back now that it can.
    if !isClosed {
      resumeSharing()
    }
  }

  private func stopSharing() {
    let task = sharingTask
    let stopping = service
    stopsUnderway += 1
    // Unstructured: turning sharing off returns at once; the service winds down behind it, and the guard holds until
    // it has.
    Task {
      await stopping?.stop()
      task?.cancel()
      stopsUnderway -= 1
    }
    service = nil
    sharing = false
    host = HostState()
  }

  private func tell(_ action: @escaping (HostService) async -> Void) {
    guard let service else {
      return
    }
    // Unstructured: a click hands the service one short call.
    Task { await action(service) }
  }

  private func forget(_ id: String) {
    guard let thisMac, let mac = macs.first(where: { $0.rowID == id }) else {
      return
    }
    let service = service
    // Unstructured: a click hands the service, or the store when not sharing, one short change.
    Task {
      do throws(LinkError) {
        if let service {
          try await service.stopAllowing(mac.key)
        } else {
          try await thisMac.store.stopAllowing(mac.key)
        }
      } catch {
        failure = .link(error)
      }
      await refreshMacs()
      forgetLook(of: mac)
    }
  }

  private func forgetOpened(_ id: String) {
    guard let thisMac, let mac = macs.first(where: { $0.rowID == id }) else {
      return
    }
    // Unstructured: a click hands the store one short change.
    Task {
      do throws(LinkError) {
        try await thisMac.store.stopOpening(mac.key)
      } catch {
        failure = .link(error)
      }
      await refreshMacs()
      forgetLook(of: mac)
    }
  }

  // A Mac no longer paired either way is forgotten, and so is the name and icon chosen for it.
  private func forgetLook(of mac: PairedMac) {
    guard !macs.contains(where: { $0.key == mac.key }) else {
      return
    }
    preferences.looks.forget(ListedMac.choiceID(key: mac.key), at: mac.address)
  }

  /// Looks for the other Macs once: the tailnet's list and the local network's, then whether each answers as sharing.
  /// Called as the panel opens; a look under way is not started again.
  func lookForMacs() {
    guard let thisMac, looking == nil else {
      return
    }
    isLooking = true
    // Unstructured: one look, which the panel's next opening may repeat. The paired Macs are asked at once, where each
    // was opened, while Tailscale is asked for the tailnet's Macs and the local network is browsed; those are asked as
    // each list comes.
    looking = Task {
      async let networkMacs = nearby.macs()
      let paired = directory.paired.compactMap(\.address)
      async let pairedAsked: Void = ask(paired, as: thisMac.identity)
      directory.onTailnet = await tailnet.macs()
      // The local network's Macs from the last look are asked with the tailnet's, as they are most likely still there.
      let first = directory.toAsk(besides: Set(paired))
      await ask(first, as: thisMac.identity)
      await pairedAsked
      directory.onNetwork = await networkMacs
      let then = directory.toAsk(besides: Set(paired + first))
      await ask(then, as: thisMac.identity)
      directory.forgetAnswers(besides: Set(paired + first + then))
      let asked = paired.count + first.count + then.count
      let onTailnet = directory.onTailnet.count
      let nearby = directory.onNetwork.count
      Log.finding.info("Found \(onTailnet) on the tailnet, \(nearby) nearby; asked \(asked)")
      looking = nil
      isLooking = false
    }
  }

  // Asks each Mac whether it is sharing, four at a time, so a large tailnet never opens dozens of handshakes at once;
  // each answer shows as it comes.
  private func ask(_ macs: [String], as identity: Identity) async {
    var waiting = macs[...]
    await withTaskGroup(of: (String, KeyHash?).self) { group in
      func next() {
        guard let asking = waiting.popFirst() else {
          return
        }
        group.addTask {
          (asking, await LinkDialer.sharingKey(asking, identity: identity))
        }
      }
      for _ in 0..<Self.probesAtOnce {
        next()
      }
      for await (address, answered) in group {
        directory.answered(address, with: answered)
        next()
      }
    }
  }

  /// Opens the Mac at `address` on the main window's card.
  ///
  /// - Parameter address: Its address, as the Mac list has it.
  func open(_ address: String) {
    guard !isClosed else { return }
    let dial = directory.opening(address)
    viewer?.connect(to: address, called: dial.name, expecting: dial.expecting)
  }

  private func refreshMacs() async {
    guard let thisMac else {
      return
    }
    directory.paired = await thisMac.store.macs
    var looks = preferences.looks
    looks.adopt(directory.paired)
    // Set only when it changes: each set writes the user defaults.
    if looks != preferences.looks {
      preferences.looks = looks
    }
    let owed = PairAgain.stays(preferences.pairAgain, paired: macs.count)
    // Set only when it changes: each set writes the user defaults.
    if owed != preferences.pairAgain {
      preferences.pairAgain = owed
    }
    let lost = PairAgain.stays(preferences.listLost, paired: macs.count)
    // Set only when it changes: each set writes the user defaults.
    if lost != preferences.listLost {
      preferences.listLost = lost
    }
  }
}
