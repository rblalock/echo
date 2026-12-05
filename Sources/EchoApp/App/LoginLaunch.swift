import AppKit

/// Whether macOS opened Echo as the person logged in, rather than the person opening it. The one place this is read:
/// the open event of a login item carries `keyAELaunchedAsLogInItem`, which is checked live on each macOS release.
enum LoginLaunch {
  /// Whether the launch event says Echo was opened at login.
  ///
  /// - Parameter event: The Apple event Echo was opened with, current in `applicationDidFinishLaunching`.
  /// - Returns: Whether it was a login item's launch.
  static func isLogin(_ event: NSAppleEventDescriptor?) -> Bool {
    guard let event, event.eventID == kAEOpenApplication else {
      return false
    }
    return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
  }

  /// Whether this launch was at login, read from the event being handled now.
  static var now: Bool {
    isLogin(NSAppleEventManager.shared().currentAppleEvent)
  }
}
