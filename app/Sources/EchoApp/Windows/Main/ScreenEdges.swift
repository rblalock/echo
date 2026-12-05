import AppKit

/// The screen's edges in full screen, decided in this one place. While the person controls the other Mac
/// (``InputRoute/isControlling(_:_:covered:)``), this Mac's menu bar, and the title bar with it, stays away, so the top
/// edge reaches the other Mac's menu bar. AppKit takes a hidden menu bar only with the Dock hidden too, though in a
/// full screen Space the Dock still comes at the bottom edge. Otherwise the edges are as macOS proposed, the title bar
/// hiding with the menu bar. Nothing here touches the screen corners.
enum ScreenEdges {
  /// The options for full screen.
  ///
  /// - Parameters:
  ///   - proposed: What macOS proposed as the window went into full screen, which carries the person's own menu bar
  ///     setting.
  ///   - controlling: Whether the person controls the other Mac.
  /// - Returns: The options, always full screen ones.
  static func options(
    proposed: NSApplication.PresentationOptions,
    controlling: Bool
  ) -> NSApplication.PresentationOptions {
    var options = proposed.union([.fullScreen, .autoHideToolbar])
    guard controlling else {
      return options
    }
    // AppKit raises for a hidden menu bar without a hidden Dock; what is hidden is no longer auto-hidden.
    options.subtract([.autoHideMenuBar, .autoHideDock])
    options.formUnion([.hideMenuBar, .hideDock])
    return options
  }

  /// The options to assign, if they differ from those in force: a settle that changes nothing assigns nothing, so
  /// settling again after macOS puts its own set back can't loop.
  ///
  /// - Parameters:
  ///   - current: The options in force.
  ///   - proposed: What macOS proposed as the window went into full screen.
  ///   - controlling: Whether the person controls the other Mac.
  /// - Returns: The options to assign, or nil when they are in force already.
  static func change(
    from current: NSApplication.PresentationOptions,
    proposed: NSApplication.PresentationOptions,
    controlling: Bool
  ) -> NSApplication.PresentationOptions? {
    let wanted = options(proposed: proposed, controlling: controlling)
    return wanted == current ? nil : wanted
  }
}
