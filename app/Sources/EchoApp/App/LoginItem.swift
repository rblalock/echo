import ServiceManagement

/// Whether Echo opens when the person logs in, as macOS records it, so the switch shows what System Settings
/// shows.
enum LoginItem {
  /// Whether it is on, or waiting for the person's approval in System Settings.
  static var isOn: Bool {
    let status = SMAppService.mainApp.status
    return status == .enabled || status == .requiresApproval
  }

  /// Turns it on or off.
  ///
  /// - Parameter on: Whether Echo opens at login.
  /// - Returns: Whether macOS took the change.
  @discardableResult
  static func set(_ on: Bool) -> Bool {
    do {
      if on {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      return true
    } catch {
      return false
    }
  }
}
