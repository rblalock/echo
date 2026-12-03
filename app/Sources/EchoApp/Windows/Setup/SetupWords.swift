import Foundation

/// Setup's words.
enum SetupWords {
  static let title = String(localized: "Welcome to Echo", comment: "Setup: title")
  static let subtitle = String(localized: "See and use your other Macs from this one.", comment: "Setup: subtitle")
  static let thisMac = String(localized: "This Mac", comment: "Setup: group")
  static let shareDetail = String(
    localized: "Your other Macs can see and use it, after you approve them.",
    comment: "Setup: what sharing does"
  )
  static let finding = String(localized: "Finding your Macs", comment: "Setup: group")
  static let tailscale = String(localized: "Tailscale", comment: "Setup: a way of finding Macs")
  static let noTailscale = String(
    localized: "Install Tailscale on your Macs to find them anywhere.",
    comment: "Setup: Tailscale is missing"
  )
  static let noneFound = String(
    localized: "No other Macs found yet. Sign in with the same account on each.",
    comment: "Setup: Tailscale found no Mac"
  )
  static let network = String(localized: "Same network", comment: "Setup: a way of finding Macs")
  static let noneNearby = String(
    localized: "No Mac sharing on this network right now.",
    comment: "Setup: Bonjour found no Mac"
  )
  static let findingFootnote = String(
    localized: "Your screen goes straight from Mac to Mac.",
    comment: "Setup: under Finding your Macs"
  )
  static let newMacs = String(localized: "New Macs", comment: "Setup: group")
  static let approve = String(localized: "You approve each Mac once", comment: "Setup: how new Macs get in")
  static let approveDetail = String(
    localized: "The first time a Mac connects, this Mac asks you. After that it is remembered.",
    comment: "Setup: under You approve each Mac once"
  )
  static let ready = String(localized: "Ready. Echo is in the menu bar.", comment: "Setup: all done")
  static let later = String(localized: "Later", comment: "Setup: closes it for now")
  static let done = String(localized: "Done", comment: "Setup: closes it for good")

  static func found(_ names: [String]) -> String {
    String(localized: "Found \(names.formatted(.list(type: .and)))", comment: "Setup: Macs Tailscale found")
  }

  static func left(_ permissions: [String]) -> String {
    String(
      localized: "Left to do: allow \(permissions.formatted(.list(type: .and))).",
      comment: "Setup: the permissions still to allow"
    )
  }
}
