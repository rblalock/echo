import Foundation

/// Checks for a newer Echo, downloads and verifies it, and installs it once no session is open and the person is at
/// this Mac, then reopens Echo: what the update card in the main window's corner follows. It decides what runs next
/// and keeps what the card shows; ``UpdateCheck`` checks, ``UpdateSteps`` stages, and ``UpdateInstall`` waits and
/// hands over.
@Observable
final class UpdateController {
  /// Where the check, download or install stands.
  private(set) var phase = UpdatePhase.idle
  /// Whether the new copy took over, so quitting goes at once.
  private(set) var handedOff = false

  private let source: UpdateSource?
  // The build as a number, which a release must be newer than.
  private let build: Int?
  private let macOS: OperatingSystemVersion
  private let preferences: Preferences
  private let gate: SessionGate
  private let steps: UpdateSteps
  private let quit: () -> Void
  private let clock: UpdateClock
  @ObservationIgnored private var work: Task<Void, Never>?
  @ObservationIgnored private var quitting = false
  // A failure no update may start past (``UpdateFailure/blocksUpdates``), which a check shows instead.
  @ObservationIgnored private var blocked: UpdateFailure?
  // A verified copy kept while something else stood in the way, so Retry checks it again and installs, without a
  // download.
  @ObservationIgnored private var kept: StagedUpdate?

  /// Creates the controller, idle.
  ///
  /// - Parameters:
  ///   - configuration: Where updates come from, this copy's build, and the macOS it runs on.
  ///   - preferences: Whether to check by itself, and when the last check was.
  ///   - gate: The app's sessions and the person's presence, which an install waits on.
  ///   - steps: Checks, stages and installs, and settles an install whose new copy wouldn't let go.
  ///   - quit: Quits this copy, once the new one took over.
  ///   - clock: The time, and waits on it.
  init(
    configuration: Configuration,
    preferences: Preferences,
    gate: SessionGate,
    steps: UpdateSteps,
    quit: @escaping () -> Void,
    clock: UpdateClock = .live
  ) {
    source = configuration.updateSource
    build = Int(configuration.build)
      .flatMap { $0 > 0 ? $0 : nil }
    macOS = configuration.macOS
    self.preferences = preferences
    self.gate = gate
    self.steps = steps
    self.quit = quit
    self.clock = clock
  }

  /// Recovery at launch couldn't finish an update: the card says what to do.
  ///
  /// - Parameter failure: Why.
  func recoveryFailed(_ failure: UpdateFailure) {
    if failure.blocksUpdates { blocked = failure }
    phase = .failed(failure, nil)
  }

  /// Puts the card away, stopping what is under way, except an install already reopening Echo or a failure the person
  /// must deal with first.
  func dismiss() {
    if case .failed(let failure, _) = phase, !failure.canDismiss { return }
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
    guard phase == .idle, source != nil, preferences.checksForUpdates, blocked == nil, !quitting,
      UpdateSchedule.isDue(after: preferences.lastUpdateCheck, at: clock.now())
    else {
      return
    }
    begin(.quietCheck)
  }

  /// A check the person asked for: the card shows it, and what it found.
  func check() {
    guard !quitting else { return }
    if let blocked {
      phase = .failed(blocked, nil)
      return
    }
    switch phase {
    case .quietCheck:
      // The quiet check under way is shown from now on.
      phase = .checking
    case .checking, .downloading, .verifying, .preparing, .waiting, .reopening:
      break
    case .failed(let failure, _) where !failure.canDismiss:
      break
    case .idle, .current, .available, .failed:
      begin(.checking)
    }
  }

  /// The card's action: downloads the newer version offered, or tries a failed check or download again.
  func primary() {
    guard !quitting, let source else { return }
    switch phase {
    case .failed(let failure, _) where !failure.canRetry:
      break
    case .failed(let failure, .some(let release)) where failure.keepsStaged && kept != nil:
      installKept(release, from: source)
    case .available(let release), .failed(_, .some(let release)):
      phase = .downloading(release, 0)
      run(release, from: source) { [steps] () throws(UpdateFailure) in
        try await steps.prepare(release, source) { self.phase = $0 }
      }
    case .failed:
      check()
    default:
      break
    }
  }

  // Starts a check, shown as `shown`: .checking, or .quietCheck.
  private func begin(_ shown: UpdatePhase) {
    dismiss()
    guard let source, let build else {
      phase = .failed(.unconfigured, nil)
      return
    }
    preferences.lastUpdateCheck = clock.now()
    phase = shown
    let previous = work
    let checking = UpdateCheck(steps: steps, clock: clock, build: build, macOS: macOS) {
      self.phase == .quietCheck
    } show: {
      self.phase = $0
    }
    // Unstructured: the card owns the check and the note after it, until dismissed or replaced.
    work = Task {
      await previous?.value
      guard !Task.isCancelled else { return }
      await checking.run(source)
    }
  }

  // Tries again to install the copy kept while something else stood in the way.
  private func installKept(_ release: UpdateRelease, from source: UpdateSource) {
    guard let staged = kept else { return }
    kept = nil
    phase = .waiting
    run(release, from: source) { staged }
  }

  private func discardKept() {
    kept?.discard()
    kept = nil
  }

  // Stages `release` with `prepare`, then installs it once Echo may.
  private func run(
    _ release: UpdateRelease,
    from source: UpdateSource,
    prepare: @escaping () async throws(UpdateFailure) -> StagedUpdate
  ) {
    let previous = work
    let install = UpdateInstall(gate: gate, steps: steps, clock: clock) {
      self.quitting
    } show: {
      self.phase = $0
    }
    // Unstructured: the card owns preparing and installing, including the cleanup after a dismissal.
    work = Task {
      await previous?.value
      guard !Task.isCancelled else { return }
      let staged: StagedUpdate
      do throws(UpdateFailure) {
        staged = try await prepare()
      } catch {
        guard !Task.isCancelled else { return }
        phase = .failed(error, release)
        return
      }
      let outcome = await install.run(staged, release: release, from: source)
      if case .failed(let failure) = outcome, failure.keepsStaged, !quitting {
        kept = staged
      } else {
        staged.discard()
      }
      ended(outcome, release: release)
    }
  }

  // Shows how an install ended, and quits once the new copy took over.
  private func ended(_ outcome: UpdateInstall.Outcome, release: UpdateRelease) {
    switch outcome {
    case .handedOff:
      handedOff = true
      // A quit under way waits for this install, and finishes once it has.
      guard !quitting else { return }
      let ending = work
      // Unstructured: AppKit can enter its quit loop synchronously; the install's own task finishes first.
      Task {
        await ending?.value
        quit()
      }
    case .failed(let failure):
      if failure.blocksUpdates { blocked = failure }
      phase = .failed(failure, release)
    case .cancelled:
      break
    }
  }
}
