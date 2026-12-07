import EchoUI
import Foundation

/// Checks for a newer Echo, downloads and verifies it, and installs it once no session is open and the person is at
/// this Mac, then reopens Echo: what the update card in the main window's corner follows.
@Observable
final class UpdateController {
  /// Swaps a staged copy in and opens it: the staged copy, the release the feed signed, and where it came from.
  typealias Install = (StagedUpdate, UpdateRelease, UpdateSource) async throws(UpdateFailure) -> Void

  /// How often opening the window checks by itself: once a day is plenty for an app that changes every few weeks,
  /// and keeps the feed's small file the only thing Echo fetches unasked.
  nonisolated static let checkEvery = Duration.seconds(86_400)

  /// Where the check, download or install stands.
  private(set) var phase = UpdatePhase.idle
  /// Whether the new copy took over, so quitting goes at once.
  private(set) var handedOff = false

  private let source: UpdateSource?
  private let transport: UpdateTransport
  // The build as the Info.plist names it, which the installed copy is checked against, and as a number.
  private let build: String
  private let buildNumber: Int?
  private let app: URL
  private let macOS: OperatingSystemVersion
  private let preferences: Preferences
  private let gate: SessionGate
  private let installing: Install
  private let quit: () -> Void
  private let clock: UpdateClock
  @ObservationIgnored private var work: Task<Void, Never>?
  @ObservationIgnored private var quitting = false
  // A failed restore leaves the copy on disk unknown: no update starts until Echo is installed again by hand.
  @ObservationIgnored private var needsReinstall = false
  // A verified copy kept while another account runs Echo, so Retry checks it again and installs, without a download.
  @ObservationIgnored private var kept: (staged: StagedUpdate, source: UpdateSource)?

  /// Creates the controller, idle.
  ///
  /// - Parameters:
  ///   - configuration: Where updates come from, this copy's build, where it runs and on which macOS.
  ///   - preferences: When the last check was.
  ///   - transport: How the feed and the image are fetched.
  ///   - gate: The app's sessions and the person's presence, which an install waits on.
  ///   - install: Swaps a staged copy in and opens it.
  ///   - quit: Quits this copy, once the new one took over.
  ///   - clock: The time, and waits on it.
  init(
    configuration: Configuration,
    preferences: Preferences,
    transport: UpdateTransport,
    gate: SessionGate,
    install: @escaping Install = { staged, release, source throws(UpdateFailure) in
      try await UpdateHandoff.install(
        staged,
        checks: .live(release: release, source: source),
        launch: UpdateHandoff.launching(signer: source.signer)
      )
    },
    quit: @escaping () -> Void,
    clock: UpdateClock = .live
  ) {
    source = configuration.updateSource
    self.transport = transport
    build = configuration.build
    buildNumber = Int(configuration.build)
      .flatMap { $0 > 0 ? $0 : nil }
    app = configuration.app
    macOS = configuration.macOS
    self.preferences = preferences
    self.gate = gate
    installing = install
    self.quit = quit
    self.clock = clock
  }

  /// Whether a check that opening the window makes by itself is due: a day after the last, or at once if the clock
  /// went back past it.
  ///
  /// - Parameters:
  ///   - last: When the last check was, if ever.
  ///   - now: The time now.
  /// - Returns: Whether to check.
  nonisolated static func isDue(after last: Date?, at now: Date) -> Bool {
    guard let last else { return true }
    return now < last || now.timeIntervalSince(last) >= TimeInterval(checkEvery.components.seconds)
  }

  /// Recovery at launch couldn't finish an update: the card says what to do.
  ///
  /// - Parameter failure: Why.
  func recoveryFailed(_ failure: UpdateFailure) {
    if failure == .restore { needsReinstall = true }
    phase = .failed(failure, nil)
  }

  /// Puts the card away, stopping what is under way, except an install already reopening Echo.
  func dismiss() {
    guard phase != .reopening else { return }
    work?.cancel()
    discardKept()
    phase = .idle
  }

  /// Before Echo quits: what is under way stops. An install gives up as it would on a launch that failed, putting the
  /// previous Echo back and stopping a new copy that opened.
  ///
  /// - Returns: The work to wait for, which ends promptly once cancelled.
  func prepareToQuit() -> Task<Void, Never>? {
    quitting = true
    work?.cancel()
    discardKept()
    if phase != .reopening {
      phase = .idle
    }
    return work
  }

  /// Opening the window checks by itself, once a day while the person leaves that on, showing the card only if a newer
  /// version is out.
  func checkWhenOpened() {
    guard phase == .idle, source != nil, preferences.checksForUpdates,
      Self.isDue(after: preferences.lastUpdateCheck, at: clock.now())
    else {
      return
    }
    checkQuietly()
  }

  /// A check the person asked for: the card shows it, and what it found.
  func check() {
    guard !quitting else { return }
    if needsReinstall {
      phase = .failed(.restore, nil)
      return
    }
    switch phase {
    case .quietCheck:
      // The quiet check under way is shown from now on.
      phase = .checking
    case .checking, .downloading, .verifying, .preparing, .waiting, .reopening:
      break
    case .idle, .current, .available, .failed:
      begin(.checking)
    }
  }

  /// The card's action: downloads the newer version offered, or tries a failed check or download again.
  func primary() {
    guard !quitting else { return }
    switch phase {
    case .failed(let failure, _) where !failure.canRetry:
      break
    case .failed(.inUse, .some(let release)) where kept != nil:
      installKept(release)
    case .available(let release), .failed(_, .some(let release)):
      download(release)
    case .failed:
      check()
    default:
      break
    }
  }

  private func checkQuietly() {
    guard !quitting, !needsReinstall else { return }
    begin(.quietCheck)
  }

  // Starts a check, shown as `shown`: .checking, or .quietCheck.
  private func begin(_ shown: UpdatePhase) {
    dismiss()
    guard let source, let build = buildNumber else {
      phase = .failed(.unconfigured, nil)
      return
    }
    preferences.lastUpdateCheck = clock.now()
    phase = shown
    let previous = work
    let macOS = macOS
    let transport = transport
    // Unstructured: the card owns the check and the note after it, until dismissed or replaced.
    work = Task {
      await previous?.value
      guard !Task.isCancelled else { return }
      do throws(UpdateFailure) {
        let release = try await source.check(through: transport)
        guard !Task.isCancelled else { return }
        if try release.available(after: build, on: macOS) {
          phase = .available(release)
        } else if phase == .quietCheck {
          phase = .idle
        } else {
          phase = .current
          try? await clock.pause(Motion.passingNote)
          guard !Task.isCancelled else { return }
          phase = .idle
        }
      } catch {
        guard !Task.isCancelled else { return }
        phase = phase == .quietCheck ? .idle : .failed(error, nil)
      }
    }
  }

  private func download(_ release: UpdateRelease) {
    guard let source else { return }
    let installed = app
    guard StagedUpdate.canInstall(at: installed) else {
      phase = .failed(.location, nil)
      return
    }
    let build = build
    let transport = transport
    beginUpdate(release, from: source) { () throws(UpdateFailure) in
      let image = try await source.download(release, through: transport) { received in
        guard !Task.isCancelled else { return }
        self.phase = .downloading(release, received)
      }
      defer { try? FileManager.default.removeItem(at: image) }
      guard !Task.isCancelled else { throw .invalid }
      self.phase = .verifying(release)
      try await source.verify(image: image, as: release)
      guard !Task.isCancelled else { throw .invalid }
      self.phase = .preparing
      return try await StagedUpdate.prepare(
        image: image,
        release: release,
        installed: installed,
        source: source,
        previousBuild: build
      )
    }
  }

  /// Downloads and stages `release` with `prepare`, then installs it once Echo is idle.
  ///
  /// - Parameters:
  ///   - release: The release.
  ///   - source: Where it came from.
  ///   - prepare: Downloads, verifies and stages it.
  func beginUpdate(
    _ release: UpdateRelease,
    from source: UpdateSource,
    prepare: @escaping () async throws(UpdateFailure) -> StagedUpdate
  ) {
    phase = .downloading(release, 0)
    run(release, from: source, prepare: prepare)
  }

  // Tries again to install the copy kept while another account ran Echo.
  private func installKept(_ release: UpdateRelease) {
    guard let (staged, source) = kept else { return }
    kept = nil
    phase = .waiting
    run(release, from: source) { staged }
  }

  private func discardKept() {
    kept?.staged.discard()
    kept = nil
  }

  private func run(
    _ release: UpdateRelease,
    from source: UpdateSource,
    prepare: @escaping () async throws(UpdateFailure) -> StagedUpdate
  ) {
    let previous = work
    // Unstructured: the card owns preparing and installing, including the cleanup after a dismissal.
    work = Task {
      await previous?.value
      guard !Task.isCancelled else { return }
      do throws(UpdateFailure) {
        let staged = try await prepare()
        await install(staged, release: release, from: source)
      } catch {
        guard !Task.isCancelled else { return }
        phase = .failed(error, release)
      }
    }
  }

  // Waits until no session is open here or from here and the person is at this Mac, closes Echo to new sessions, and
  // installs. Each wait ends on a change to what it waits for, or when sharing said to ask again.
  private func install(_ staged: StagedUpdate, release: UpdateRelease, from source: UpdateSource) async {
    var keeps = false
    defer {
      if !keeps { staged.discard() }
    }
    while !Task.isCancelled {
      guard gate.isIdle(), gate.isPresent() else {
        phase = .waiting
        await until { self.gate.isIdle() && self.gate.isPresent() }
        continue
      }
      switch await gate.close() {
      case .retry(let after):
        phase = .waiting
        try? await clock.pause(after)
      case .closed:
        // Closing waits for sessions to let go: the person may have left meanwhile, or the card been put away.
        guard !Task.isCancelled, gate.isPresent() else {
          // Quitting stops sharing for good.
          if !quitting { gate.resume() }
          continue
        }
        keeps = await finish(staged, release: release, from: source)
        return
      }
    }
  }

  // Installs, and says whether the staged copy is kept for Retry.
  private func finish(_ staged: StagedUpdate, release: UpdateRelease, from source: UpdateSource) async -> Bool {
    phase = .reopening
    do throws(UpdateFailure) {
      try await installing(staged, release, source)
      handedOff = true
      // A quit under way waits for this install, and finishes once it has.
      if !quitting {
        let ending = work
        // Unstructured: AppKit can enter its quit loop synchronously; the install's own task finishes first.
        Task {
          await ending?.value
          quit()
        }
      }
      return false
    } catch {
      // This copy goes on running whatever happened on disk, so the Mac is given back: unless quitting, or a new
      // copy that couldn't be stopped may be sharing it.
      if !quitting, error != .unstopped { gate.resume() }
      if error == .restore {
        recoveryFailed(error)
      } else {
        phase = .failed(error, release)
      }
      guard error == .inUse, !quitting else { return false }
      kept = (staged, source)
      return true
    }
  }
}
