import AppKit

/// Opens a new copy of Echo: to see a permission turned on, or to finish an update.
enum Reopen {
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
    // As long as quitting waits: the new copy opens then even if letting go hasn't finished.
    firstOf(letGo, orAfter: AppDelegate.quitLimit) {
      // Unstructured: the open runs to its end on its own; quitting, or carrying on, follows it.
      Task {
        do {
          _ = try await open(app)
          NSApplication.shared.terminate(nil)
        } catch {
          failed()
        }
      }
    }
  }

  /// Opens a new copy of the Echo at `app`, beside this one.
  ///
  /// - Parameters:
  ///   - app: Where Echo is.
  ///   - arguments: What the new copy is opened with.
  /// - Returns: The new copy.
  /// - Throws: Why Launch Services couldn't open it, as when the person declined a prompt.
  nonisolated static func open(_ app: URL, arguments: [String] = []) async throws -> NSRunningApplication {
    let options = NSWorkspace.OpenConfiguration()
    options.createsNewApplicationInstance = true
    options.arguments = arguments
    return try await NSWorkspace.shared.openApplication(at: app, configuration: options)
  }
}
