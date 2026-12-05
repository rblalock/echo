import Foundation

extension Notification.Name {
  /// Posted by macOS, on the distributed notification center, whenever an app's Accessibility permission changes.
  static let accessibilityChanged = Notification.Name("com.apple.accessibility.api")
}
