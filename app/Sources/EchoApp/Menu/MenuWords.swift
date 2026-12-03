import Foundation

/// The menu bar item's and panel's words.
enum MenuWords {
  static let title = String(localized: "Echo", comment: "The menu bar item's name")
  static let share = String(localized: "Share this Mac", comment: "Panel: the sharing switch")
  static let sharingOn = String(
    localized: "On. Macs you approved can open it.",
    comment: "Panel: what sharing means while on"
  )
  static let sharingOff = String(
    localized: "Off. No other Mac can see it.",
    comment: "Panel: what sharing means while off"
  )
  static let yourMacs = String(localized: "Your Macs", comment: "Panel: the list of the person's other Macs")
  static let noMacs = String(
    localized: "No other Mac with Echo found on Tailscale or this network.",
    comment: "Panel: the Mac list is empty"
  )
  static let sharing = String(localized: "Sharing", comment: "Panel: a Mac that can be opened")
  static let notSharing = String(localized: "Not sharing", comment: "Panel: a Mac online but not shared")
  static let offline = String(localized: "Offline", comment: "Panel: a Mac the tailnet sees offline")
  static let looking = String(localized: "Looking…", comment: "Panel: a Mac not yet checked")
  static let connecting = String(localized: "Connecting…", comment: "Panel: the Mac being opened")
  static let otherKey = String(
    localized: "Not the Mac you paired",
    comment: "Panel: a paired Mac answering with another key"
  )
  static let reopenFailed = String(
    localized: "Echo couldn't open again. Quit it, then open it yourself.",
    comment: "Panel: Reopen failed"
  )
  static let inUse = String(localized: "In use by another Mac", comment: "Menu bar item, spoken: someone uses this Mac")
  static let off = String(localized: "Not sharing", comment: "Menu bar item, spoken: sharing is off")
  static let open = String(localized: "Open", comment: "Panel: opens a Mac in a window")
  static let stop = String(localized: "Stop", comment: "Panel: ends the session of the Mac using this one")
  static let settings = String(localized: "Settings…", comment: "Panel: opens Settings")
  static let quit = String(localized: "Quit Echo", comment: "Panel: quits the app")

  static func controlling(since time: String) -> String {
    String(localized: "Controlling · since \(time)", comment: "Panel: a Mac controlling this one, and since when")
  }

  static func watching(since time: String) -> String {
    String(localized: "Watching · since \(time)", comment: "Panel: a Mac watching this one, and since when")
  }
}
