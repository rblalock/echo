import Foundation

/// What is under the point where files were let go, on this Mac's screen.
struct DropSpot: Equatable, Sendable {
  /// The frontmost window there, by its number; nil when there is none.
  var window: UInt32?
  /// Whether that window is one of Echo's own, which a drop never reaches.
  var isEcho = false
  /// The folder a drop there saves into when it isn't taken: the desktop's; nil for anything else, a Finder window
  /// too, as neither Accessibility nor the window server says which folder one shows.
  var folder: URL?

  /// What it is, for the log: never a name or a path.
  var kind: String {
    if isEcho {
      return "Echo's own window"
    }
    if folder != nil {
      return "the desktop"
    }
    return window == nil ? "nothing" : "a window"
  }
}
