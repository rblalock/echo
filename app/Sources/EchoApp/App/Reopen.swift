import AppKit

/// Opens a new copy of Echo and quits this one, so the new one sees a permission turned on.
enum Reopen {
  // As long as quitting waits: the new copy opens then even if letting go hasn't finished.
  private static let limit = Duration.seconds(2)

  /// Opens the copy at `app` once this one has let go of what the new one needs, such as Echo's port, then quits.
  ///
  /// - Parameters:
  ///   - app: Where Echo is.
  ///   - letGo: Ends this copy's visit and sharing, leaving sharing's setting as it is.
  ///   - failed: Called when the new copy couldn't open, so this one carries on.
  static func now(
    _ app: URL,
    after letGo: @escaping @MainActor () async -> Void,
    failed: @escaping @MainActor () -> Void
  ) {
    firstOf(letGo, orAfter: limit) {
      open(app, failed: failed)
    }
  }

  private static func open(_ app: URL, failed: @escaping @MainActor () -> Void) {
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.createsNewApplicationInstance = true
    NSWorkspace.shared.openApplication(at: app, configuration: configuration) { _, error in
      // Unstructured: the completion arrives off the main actor; quitting, or carrying on, is the app's.
      Task { @MainActor in
        guard error == nil else {
          failed()
          return
        }
        NSApplication.shared.terminate(nil)
      }
    }
  }
}
