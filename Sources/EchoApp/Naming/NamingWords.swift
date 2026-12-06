import EchoUI
import Foundation

/// The words for changing a Mac's name and icon.
enum NamingWords {
  static let name = String(localized: "Name", comment: "Name and icon editor: what VoiceOver calls the name's field")
  static let icon = String(localized: "Icon", comment: "Name and icon editor: what VoiceOver calls the icons")
  static let reset = String(
    localized: "Reset",
    comment: "Name and icon editor: button that gives back the Mac's own name and icon"
  )
  static let cancel = String(localized: "Cancel", comment: "Name and icon editor: button")
  static let save = String(localized: "Save", comment: "Name and icon editor: button")
  static let onlyHere = String(
    localized: "Only this Mac uses this name.",
    comment: "Name and icon editor, for another Mac: under the name"
  )
  static let othersSee = String(
    localized: "Other Macs see this name.",
    comment: "Name and icon editor, for this Mac: under the name"
  )
  static let rename = String(localized: "Rename", comment: "A Mac's row, right-click: change its name in place")
  static let editLook = String(
    localized: "Edit Name and Icon…",
    comment: "A Mac's row, right-click, and the pencil on its page: open the name and icon editor"
  )
  static let edit = String(
    localized: "Edit…",
    comment: "Settings › Sharing, this Mac's panel: opens the name and icon editor"
  )

  /// What VoiceOver and the pointer's help call an icon.
  static func icon(_ icon: MacIcon) -> String {
    switch icon {
    case .laptop: String(localized: "Laptop", comment: "Name and icon editor: an icon")
    case .macBook: String(localized: "MacBook", comment: "Name and icon editor: an icon, the MacBook with a notch")
    case .iMac: String(localized: "iMac", comment: "Name and icon editor: an icon")
    case .macMini: String(localized: "Mac mini", comment: "Name and icon editor: an icon")
    case .macStudio: String(localized: "Mac Studio", comment: "Name and icon editor: an icon")
    case .macPro: String(localized: "Mac Pro", comment: "Name and icon editor: an icon")
    case .display: String(localized: "Display", comment: "Name and icon editor: an icon")
    }
  }
}
