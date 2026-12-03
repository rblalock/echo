import AppKit
import ApplicationServices
import CoreGraphics

/// A permission Echo needs from macOS: Screen Recording to share this screen, Accessibility to post input here
/// and to send system shortcuts from here.
enum Permission: String, CaseIterable {
  case screenRecording
  case accessibility

  /// Whether macOS allows it now.
  var isOn: Bool {
    switch self {
    case .screenRecording: CGPreflightScreenCaptureAccess()
    case .accessibility: AXIsProcessTrusted()
    }
  }

  /// Asks macOS, which shows its own prompt the first time.
  func ask() {
    switch self {
    case .screenRecording:
      _ = CGRequestScreenCaptureAccess()
    case .accessibility:
      let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
      _ = AXIsProcessTrustedWithOptions(options)
    }
  }

  /// Opens its pane in Privacy & Security.
  func openSettings() {
    let anchor =
      switch self {
      case .screenRecording: "Privacy_ScreenCapture"
      case .accessibility: "Privacy_Accessibility"
      }
    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
      NSWorkspace.shared.open(url)
    }
  }
}
