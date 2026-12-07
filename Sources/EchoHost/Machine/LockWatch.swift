import CoreGraphics
import Foundation

/// Tells whether this Mac's screen is locked: at once, and on every change, from the distributed notifications macOS
/// posts for it. They are taken even while Echo isn't the active app, which AppKit would otherwise hold back.
public final class LockWatch: NSObject, @unchecked Sendable {
  // Unchecked: `changed` is set once, and the notification center calls in on its own thread.
  private let changed: @Sendable (Bool) -> Void

  /// Starts watching; `changed` is called with the current state first.
  ///
  /// - Parameter changed: Called with true when the screen is locked, false when it isn't, on no particular thread.
  init(_ changed: @escaping @Sendable (Bool) -> Void) {
    self.changed = changed
    super.init()
    let center = DistributedNotificationCenter.default()
    for (name, selector) in [
      ("com.apple.screenIsLocked", #selector(screenLocked)), ("com.apple.screenIsUnlocked", #selector(screenUnlocked)),
    ] {
      center.addObserver(
        self,
        selector: selector,
        name: .init(name),
        object: nil,
        suspensionBehavior: .deliverImmediately
      )
    }
    changed(Self.isLocked)
  }

  /// Stops watching.
  func stop() {
    DistributedNotificationCenter.default()
      .removeObserver(self)
  }

  @objc private func screenLocked() {
    changed(true)
  }

  @objc private func screenUnlocked() {
    changed(false)
  }

  /// Whether this Mac's screen is locked now.
  public static var isLocked: Bool {
    let session = CGSessionCopyCurrentDictionary() as? [String: Any]
    return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
  }

  /// Whether this account's session is the one in front, rather than another account's after a switch of users.
  public static var isOnConsole: Bool {
    let session = CGSessionCopyCurrentDictionary() as? [String: Any]
    return session?[kCGSessionOnConsoleKey as String] as? Bool ?? false
  }
}
