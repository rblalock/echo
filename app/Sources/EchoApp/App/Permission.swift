import ApplicationServices
import CoreGraphics
import Foundation

/// A permission Echo needs from macOS: Screen Recording to share this screen, Accessibility to post input here
/// and to send system shortcuts from here.
enum Permission: String, CaseIterable, Codable {
  case screenRecording
  case accessibility

  /// The order the guide takes them in: Screen Recording last, as it ends by reopening Echo.
  static let guideOrder: [Permission] = [.accessibility, .screenRecording]

  // macOS 27 renamed Accessibility's list in Privacy & Security.
  private static let deviceControlSince = 27

  /// Whether macOS allows it now.
  var isOn: Bool {
    switch self {
    case .screenRecording: CGPreflightScreenCaptureAccess()
    case .accessibility: AXIsProcessTrusted()
    }
  }

  /// The permissions a place shows, in its rows' order: Screen Recording only while this Mac is shared, as a Mac
  /// used only to look from needs Accessibility alone.
  ///
  /// - Parameter sharing: Whether this Mac is shared.
  /// - Returns: The permissions.
  static func needed(sharing: Bool) -> [Permission] {
    allCases.filter { $0 != .screenRecording || sharing }
  }

  /// Its list in Privacy & Security.
  var settingsURL: URL? {
    let anchor =
      switch self {
      case .screenRecording: "Privacy_ScreenCapture"
      case .accessibility: "Privacy_Accessibility"
      }
    return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")
  }

  /// Its name as System Settings shows it on a version of macOS.
  func title(on macOS: OperatingSystemVersion) -> String {
    switch self {
    case .screenRecording:
      SettingsWords.screenRecording
    case .accessibility:
      macOS.majorVersion >= Self.deviceControlSince ? SettingsWords.deviceControl : SettingsWords.accessibility
    }
  }
}
