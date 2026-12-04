import CoreGraphics

/// The window a drop at a point reaches, from the window server's list, front to back: the first that holds the point,
/// past the pointer, which the window server lists as a window of its own right where a drop is let go, and past clear
/// overlays the size of the whole screen, as Notification Center's and the Dock's are, which take only what lands on
/// what they draw.
struct FrontWindow: Equatable, Sendable {
  /// The pointer's level, and anything above it, which nothing is ever dropped on.
  static let pointer = Int(CGWindowLevelForKey(.cursorWindow))

  /// Its number.
  var number: UInt32
  /// The process that owns it.
  var owner: Int32
  /// Its level: below 0 is the desktop, 0 an app's window, above 0 the menu bar, the Dock and the like.
  var layer: Int
  /// Where it is, in global points from the top left.
  var bounds: CGRect

  /// Whether it is the desktop, under every window.
  var isDesktop: Bool {
    layer < 0
  }

  /// The window a drop at a point reaches.
  ///
  /// - Parameters:
  ///   - point: The point, in global points from the top left.
  ///   - windows: The windows on screen, front to back.
  /// - Returns: The window, or nil when none holds the point.
  static func at(_ point: CGPoint, in windows: [FrontWindow]) -> FrontWindow? {
    let holding = windows.filter { $0.layer < pointer && $0.bounds.contains(point) }
    // The last window holding the point is the screen's own backdrop: an overlay as large passes drops through.
    guard let screen = holding.last?.bounds else {
      return nil
    }
    return holding.first { !($0.layer > 0 && $0.bounds.contains(screen)) }
  }
}
