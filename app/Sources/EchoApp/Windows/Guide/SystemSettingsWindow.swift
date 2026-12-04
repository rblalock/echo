import AppKit
import CoreGraphics

/// Where System Settings' window is, so the guide can sit beside it. Read from the window list's bounds and owners
/// alone, which need no Screen Recording (only windows' names do).
enum SystemSettingsWindow {
  /// System Settings' bundle identifier.
  static let bundleIdentifier = "com.apple.systempreferences"

  /// System Settings' window on screen now, in AppKit's coordinates; nil when it shows none.
  static func frame() -> CGRect? {
    let owners = Set(
      NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
        .map(\.processIdentifier)
    )
    guard !owners.isEmpty,
      let primary = NSScreen.screens.first,
      let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID),
      let windows = list as? [[String: Any]],
      let bounds = largest(in: windows, ownedBy: owners)
    else {
      return nil
    }
    return appKit(bounds, primaryTop: primary.frame.maxY)
  }

  /// The largest normal window `owners` have among `windows`, in the window list's coordinates: System Settings'
  /// window, never one of its sheets, nor the panel its list's + opens, which another process owns.
  ///
  /// - Parameters:
  ///   - windows: The window list's entries.
  ///   - owners: System Settings' process identifiers.
  /// - Returns: The window's bounds, measured from the top left.
  static func largest(in windows: [[String: Any]], ownedBy owners: Set<pid_t>) -> CGRect? {
    windows.filter { window in
      (window[kCGWindowOwnerPID as String] as? pid_t)
        .map(owners.contains) == true && window[kCGWindowLayer as String] as? Int == 0
    }
    .compactMap { window in
      (window[kCGWindowBounds as String] as? NSDictionary)
        .flatMap { CGRect(dictionaryRepresentation: $0) }
    }
    .filter { !$0.isEmpty }
    .max { $0.width * $0.height < $1.width * $1.height }
  }

  /// `bounds` from the window list, measured down from the primary screen's top, in AppKit's coordinates, measured
  /// up from its bottom.
  ///
  /// - Parameters:
  ///   - bounds: The window list's bounds.
  ///   - primaryTop: The primary screen's top, in AppKit's coordinates.
  /// - Returns: The same rectangle for AppKit.
  static func appKit(_ bounds: CGRect, primaryTop: CGFloat) -> CGRect {
    CGRect(x: bounds.minX, y: primaryTop - bounds.maxY, width: bounds.width, height: bounds.height)
  }
}
