import AppKit

/// Follows this Mac's screen locking, its sleep and a switch to another user while a visit shows, as an ``Away``.
/// The lock notices are taken at once, even while Echo isn't the active app, which AppKit would otherwise hold back.
final class AwayWatch: NSObject {
  // What each notice starts or ends, by the center that posts it.
  private static let machine: [Notification.Name: (reason: Away.Reason, holds: Bool)] = [
    NSWorkspace.willSleepNotification: (.asleep, true),
    NSWorkspace.didWakeNotification: (.asleep, false),
    NSWorkspace.sessionDidResignActiveNotification: (.otherUser, true),
    NSWorkspace.sessionDidBecomeActiveNotification: (.otherUser, false),
  ]
  private static let screen: [Notification.Name: (reason: Away.Reason, holds: Bool)] = [
    Notification.Name("com.apple.screenIsLocked"): (.locked, true),
    Notification.Name("com.apple.screenIsUnlocked"): (.locked, false),
  ]

  private let changed: () -> Void
  private var away = Away()
  private var watching = false

  /// Creates the watch, not yet watching.
  ///
  /// - Parameter changed: Called on the main thread after each notice.
  init(changed: @escaping () -> Void) {
    self.changed = changed
  }

  /// Whether this Mac is locked, asleep or switched to another user.
  var isAway: Bool {
    away.isAway
  }

  /// Starts watching.
  ///
  /// - Parameter now: How this Mac stands as watching begins; at its screen unless given.
  func start(from now: Away = Away()) {
    guard !watching else {
      return
    }
    watching = true
    away = now
    let workspace = NSWorkspace.shared.notificationCenter
    for name in Self.machine.keys {
      workspace.addObserver(self, selector: #selector(noticed), name: name, object: nil)
    }
    let distributed = DistributedNotificationCenter.default()
    for name in Self.screen.keys {
      distributed.addObserver(
        self,
        selector: #selector(noticed),
        name: name,
        object: nil,
        suspensionBehavior: .deliverImmediately
      )
    }
  }

  /// Stops watching.
  func stop() {
    guard watching else {
      return
    }
    watching = false
    NSWorkspace.shared.notificationCenter
      .removeObserver(self)
    DistributedNotificationCenter.default()
      .removeObserver(self)
  }

  @objc private func noticed(_ notification: Notification) {
    guard let change = Self.machine[notification.name] ?? Self.screen[notification.name] else {
      return
    }
    away.note(change.reason, holds: change.holds)
    changed()
  }
}
