import Foundation

/// The main menu's words.
enum MainMenuWords {
  static let edit = String(localized: "Edit", comment: "Main menu")
  static let copy = String(localized: "Copy", comment: "Main menu: Edit")
  static let paste = String(localized: "Paste", comment: "Main menu: Edit")
  static let selectAll = String(localized: "Select All", comment: "Main menu: Edit")
  static let view = String(localized: "View", comment: "Main menu")
  static let stats = String(localized: "Show Stats", comment: "Main menu: View, shows the stats over the picture")
  static let hideStats = String(localized: "Hide Stats", comment: "Main menu: View, hides the stats")
  static let takeControl = String(
    localized: "Take Control",
    comment: "Main menu: View, the control shortcut while watching"
  )
  static let giveBack = String(
    localized: "Give Back Control",
    comment: "Main menu: View, the control shortcut while controlling"
  )
  static let about = String(localized: "About Echo", comment: "Main menu: Echo")
  static let hide = String(localized: "Hide Echo", comment: "Main menu: Echo")
  static let hideOthers = String(localized: "Hide Others", comment: "Main menu: Echo")
  static let showAll = String(localized: "Show All", comment: "Main menu: Echo")
  static let window = String(localized: "Window", comment: "Main menu")
  static let minimize = String(localized: "Minimize", comment: "Main menu: Window")
  static let close = String(localized: "Close", comment: "Main menu: Window")
  static let zoom = String(localized: "Zoom", comment: "Main menu: Window")
  static let bringAllToFront = String(localized: "Bring All to Front", comment: "Main menu: Window")
  static let fit = String(localized: "Fit", comment: "Main menu: View, ⌘0")
  static let actualSize = String(localized: "Actual Size", comment: "Main menu: View, ⌘1")
  static let enterFullScreen = String(localized: "Enter Full Screen", comment: "Main menu: View, ⌃⌘F")
}
