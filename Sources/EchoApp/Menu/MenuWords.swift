import Foundation

/// The menu bar item's and panel's words.
enum MenuWords {
  static let title = String(localized: "Echo", comment: "The menu bar item's name")
  static let checkUpdates = String(
    localized: "Check for Updates…",
    comment: "Panel and main menu: checks for a newer Echo, on the update card"
  )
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
  static let noMacsTitle = String(localized: "No other Macs yet", comment: "Panel: the Mac list is empty")
  static let noMacsDetail = String(
    localized: "On your other Mac, open Echo and turn on Share this Mac.",
    comment: "Panel: what to do when the Mac list is empty"
  )
  static let openSetup = String(localized: "Open Setup", comment: "Panel: opens Setup, from the empty Mac list")
  static let lookingForMacs = String(
    localized: "Looking for your Macs…",
    comment: "Panel: the Mac list is empty while a look is under way"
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
  static let offlineHint = String(
    localized: "Offline. Wake it, or check Tailscale.",
    comment: "Panel: an offline Mac's row, under the pointer"
  )
  static let openHere = String(localized: "Open here", comment: "Panel: the Mac open in Echo on this Mac")
  static let reopenFailed = String(
    localized: "Echo couldn't open again. Quit it, then open it yourself.",
    comment: "Setup and Settings: Reopen failed"
  )
  static let sharingCouldntStart = String(
    localized: "Sharing couldn't start",
    comment: "Panel: the title of the problem when sharing couldn't start"
  )
  static let anotherCopy = String(
    localized: "Another copy of Echo may be open. Quit it, then try again.",
    comment: "Panel: why sharing couldn't start, and what to do"
  )
  static let tryAgain = String(localized: "Try Again", comment: "Panel: starts sharing again after it couldn't start")
  static let pairAgainTitle = String(
    localized: "Pair your Macs again",
    comment: "Panel: the title of the problem when the Macs paired before must pair again"
  )
  static let pairAgainDetail = String(
    localized: "Echo keeps this Mac's key safer now, so earlier pairings ended.",
    comment: "Panel: why the Macs paired before must pair again"
  )
  static let listLostDetail = String(
    localized: "This Mac's list of paired Macs was lost, so earlier pairings ended.",
    comment: "Panel: why the Macs paired before must pair again, when the saved list was gone or couldn't be trusted"
  )
  static let listLost = String(
    localized: """
      This Mac's list of paired Macs was lost, so Echo started a new one. On each Mac paired with this one, forget \
      this Mac in Settings, then pair again.
      """,
    comment: "Setup and Settings: the saved list of paired Macs was gone or couldn't be trusted at launch"
  )
  static let showMacs = String(localized: "Show Macs", comment: "Panel: opens Settings at the Macs")
  static let done = String(localized: "Done", comment: "Panel: puts away that the Macs must pair again")
  static let couldntReopen = String(
    localized: "Echo couldn't reopen",
    comment: "Panel: the title of the problem when Reopen failed"
  )
  static let quitAndOpen = String(
    localized: "Quit it, then open it again.",
    comment: "Panel: what to do when Reopen failed"
  )
  static let inUse = String(localized: "In use by another Mac", comment: "Menu bar item, spoken: someone uses this Mac")
  static let off = String(localized: "Not sharing", comment: "Menu bar item, spoken: sharing is off")
  static let open = String(localized: "Open", comment: "Panel: opens a Mac here")
  static let switchTo = String(
    localized: "Switch",
    comment: "Panel: leaves the Mac open here and opens this one instead"
  )
  static let show = String(localized: "Show", comment: "Panel: brings the window of the Mac open here forward")
  static let check = String(
    localized: "Check…",
    comment: "Panel: opens a Mac that answered with another key, which explains"
  )
  static let stop = String(localized: "Stop", comment: "Panel: ends the session of the Mac using this one")
  static let settings = String(localized: "Settings…", comment: "Panel: opens Settings")
  static let quit = String(localized: "Quit Echo", comment: "Panel: quits the app")

  static let needsScreenRecording = String(
    localized: "Echo needs Screen Recording to share it.",
    comment: "Panel: under the Mac connected, when Screen Recording is off for Echo here and it sees no picture"
  )
  static let needsAccessibility = String(
    localized: "To let it control this Mac, turn on Accessibility for Echo.",
    comment: "Panel: under a Mac allowed to control this one that only watches, as Accessibility is off here"
  )

  static func controlling(since time: String) -> String {
    String(localized: "Controlling · since \(time)", comment: "Panel: a Mac controlling this one, and since when")
  }

  static func connected(since time: String) -> String {
    String(
      localized: "Connected · since \(time)",
      comment: "Panel: a Mac connected that sees no picture, and since when"
    )
  }

  static func watchingOnly(since time: String) -> String {
    String(
      localized: "Watching only · since \(time)",
      comment: "Panel: a Mac allowed to control that only watches, as Accessibility is off here, and since when"
    )
  }

  static func turnOnSharing(_ name: String) -> String {
    String(
      localized: "Turn on sharing on \(name) to open it",
      comment: "Panel: a Mac not sharing, under the pointer; the name is that Mac's"
    )
  }

  static func watching(since time: String) -> String {
    String(localized: "Watching · since \(time)", comment: "Panel: a Mac watching this one, and since when")
  }
}
