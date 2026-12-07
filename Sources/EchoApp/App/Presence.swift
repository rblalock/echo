import EchoHost
import Observation

/// Whether the person is at this Mac: not when its screen is locked, it sleeps, or another account is in front.
/// Observable, so work that must wait for them, as an update reopening Echo, waits on it.
@Observable
final class Presence {
  /// Whether the person is away now.
  private(set) var isAway: Bool
  @ObservationIgnored private var watch: AwayWatch?

  /// Starts following the person's presence: from how the session stands now, then by the notices macOS posts.
  init() {
    var now = Away()
    now.note(.locked, holds: LockWatch.isLocked)
    now.note(.otherUser, holds: !LockWatch.isOnConsole)
    isAway = now.isAway
    let watch = AwayWatch { [weak self] in
      self?.isAway = self?.watch?.isAway ?? false
    }
    watch.start(from: now)
    self.watch = watch
  }
}
