import AppKit

/// Follows the person moving to another Space while a visit shows: the window's Space is then not the one on screen,
/// though macOS may leave the window key, for as much as a second coming back.
final class SpaceWatch: NSObject {
  private let changed: () -> Void
  private var watching = false

  /// Creates the watch, not yet watching.
  ///
  /// - Parameter changed: Called on the main thread after each change of Space.
  init(changed: @escaping () -> Void) {
    self.changed = changed
  }

  /// Starts watching.
  func start() {
    guard !watching else {
      return
    }
    watching = true
    NSWorkspace.shared.notificationCenter
      .addObserver(self, selector: #selector(noticed), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
  }

  /// Stops watching.
  func stop() {
    guard watching else {
      return
    }
    watching = false
    NSWorkspace.shared.notificationCenter
      .removeObserver(self)
  }

  @objc private func noticed(_ notification: Notification) {
    changed()
  }
}
