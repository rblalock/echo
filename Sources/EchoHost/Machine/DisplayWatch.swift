import AppKit

/// Tells when this Mac's displays change: one is plugged in or out, or its resolution changes.
final class DisplayWatch: Sendable {
  /// One element per change.
  let changes: AsyncStream<Void>
  private let watching: Task<Void, Never>

  init() {
    let (changes, report) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    self.changes = changes
    // Unstructured: follows the changes until `stop()` cancels it.
    watching = Task {
      let center = NotificationCenter.default
      let changes = center.notifications(named: NSApplication.didChangeScreenParametersNotification)
      for await _ in changes.map({ _ in () }) {
        report.yield()
      }
      report.finish()
    }
  }

  /// Stops telling.
  func stop() {
    watching.cancel()
  }
}
