/// The words of a sidebar's toggle: what it does now, and its shortcut, as the pointer resting on it shows.
public struct SidebarToggleState: Equatable, Sendable {
  /// "Show Sidebar".
  public var show: String
  /// "Hide Sidebar".
  public var hide: String
  /// The toggle's shortcut, as written: "⌃⌘S".
  public var keys: String

  /// Creates the words.
  public init(show: String, hide: String, keys: String) {
    self.show = show
    self.hide = hide
    self.keys = keys
  }

  /// What the toggle says it does: show the sidebar while it is away, else hide it.
  ///
  /// - Parameter shown: Whether the sidebar shows now.
  /// - Returns: The toggle's name.
  public func name(shown: Bool) -> String {
    shown ? hide : show
  }

  /// The toggle's name with its shortcut, as the pointer resting on it shows.
  ///
  /// - Parameter shown: Whether the sidebar shows now.
  /// - Returns: The help.
  public func help(shown: Bool) -> String {
    "\(name(shown: shown)) (\(keys))"
  }
}
