import EchoHost

/// One install of a staged copy, from waiting to handing over: it waits until no session is open here or from here and
/// the person is at this Mac, closes Echo to new sessions, swaps the copy in, and gives the Mac back whenever it
/// doesn't hand over.
struct UpdateInstall {
  /// How an install ended.
  enum Outcome: Equatable {
    /// The new copy took over: this one quits.
    case handedOff
    /// It didn't install, and Echo is open to sessions again unless quitting.
    case failed(UpdateFailure)
    /// It stopped before installing, as the card was put away or Echo quits.
    case cancelled
  }

  /// The app's sessions and the person's presence.
  let gate: SessionGate
  /// Installs, and settles an install whose new copy wouldn't let go.
  let steps: UpdateSteps
  /// The waits sharing asks for.
  let clock: UpdateClock
  /// Whether Echo quits, which ends sharing for good, so nothing is given back.
  let quitting: () -> Bool
  /// Shows where the install stands.
  let show: (UpdatePhase) -> Void

  /// Installs `staged` once Echo may. Each wait ends on a change to what it waits for, or when sharing said to ask
  /// again.
  ///
  /// - Parameters:
  ///   - staged: The verified copy.
  ///   - release: The release it is.
  ///   - source: Where it came from.
  /// - Returns: How it ended.
  func run(_ staged: StagedUpdate, release: UpdateRelease, from source: UpdateSource) async -> Outcome {
    while !Task.isCancelled {
      guard gate.isIdle(), gate.isPresent() else {
        show(.waiting)
        await until { gate.isIdle() && gate.isPresent() }
        continue
      }
      switch await gate.close() {
      case .retry(let after):
        show(.waiting)
        try? await clock.pause(after)
      case .closed:
        // Closing waits for sessions to let go: the person may have left meanwhile, or the card been put away.
        guard !Task.isCancelled, gate.isPresent() else {
          giveBack()
          continue
        }
        return await install(staged, release: release, from: source)
      }
    }
    return .cancelled
  }

  private func install(_ staged: StagedUpdate, release: UpdateRelease, from source: UpdateSource) async -> Outcome {
    show(.reopening)
    do throws(UpdateFailure) {
      try await steps.install(staged, release, source)
      return .handedOff
    } catch .unstopped where !quitting() {
      return await settle(release)
    } catch {
      // This copy goes on running whatever happened on disk, so the Mac is given back.
      giveBack()
      return .failed(error)
    }
  }

  // A new copy that may still share this Mac: Echo stays closed, the card saying so, until no other copy runs; then
  // the install is finished or undone as the next launch would, and the Mac given back.
  private func settle(_ release: UpdateRelease) async -> Outcome {
    show(.failed(.unstopped, release))
    await steps.othersGone()
    guard !Task.isCancelled else { return .cancelled }
    defer { giveBack() }
    do throws(UpdateFailure) {
      return .failed(try await steps.recover() ? .launch : .changed)
    } catch .busy {
      // Another install holds the folder: the pending one stays for the next launch to settle.
      return .failed(.unfinished)
    } catch {
      return .failed(error)
    }
  }

  // Opens Echo to sessions again, with sharing as the person left it; quitting ends sharing for good instead.
  private func giveBack() {
    if !quitting() { gate.resume() }
  }
}
