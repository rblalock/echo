#if DEBUG
  import AppKit

  /// A debug build's own menu, for making a stall on purpose: it holds the links dialled so far both ways for a while,
  /// above QUIC, so the window's stages, the standby and the safety rules can be tried; a real stall, with QUIC's own
  /// loss recovery, is made through a relay. Never in a release build.
  enum DebugMenu {
    // Past the second after which the picture pauses, past the three after which the window says Reconnecting, past
    // the five after which a link is given up, and a long outage.
    private static let holds: [Duration] = [.seconds(2), .seconds(4), .seconds(8), .seconds(30)]

    /// The menu.
    ///
    /// - Parameter hold: Holds the visit's link for the time given.
    /// - Returns: Its item in the menu bar.
    static func make(hold: @escaping (Duration) -> Void) -> NSMenuItem {
      let menu = NSMenu(title: "Debug")
      for duration in holds {
        let seconds = duration.components.seconds
        menu.addItem(MenuAction.item("Hold the Link for \(seconds) Seconds", chord: nil) { hold(duration) })
      }
      let item = NSMenuItem(title: "Debug", action: nil, keyEquivalent: "")
      item.submenu = menu
      return item
    }
  }
#endif
