import LocalAuthentication

/// Asks macOS to confirm that the Mac's owner is there: Touch ID, an Apple Watch, or the login password, in a dialog
/// that no posted event, accessibility press or other Mac can answer.
enum OwnerCheck {
  /// Whether the owner confirmed; cancelling the task takes the dialog away.
  ///
  /// - Parameter reason: Ends the sentence "Echo is trying to …" in the dialog.
  /// - Returns: True once confirmed; false when cancelled, failed, or when this Mac can't ask.
  static func confirm(_ reason: String) async -> Bool {
    let context = LAContext()
    return await withTaskCancellationHandler {
      do {
        return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
      } catch {
        Log.input.notice("Allow wasn't confirmed: \(error.localizedDescription, privacy: .public)")
        return false
      }
    } onCancel: {
      context.invalidate()
    }
  }
}
