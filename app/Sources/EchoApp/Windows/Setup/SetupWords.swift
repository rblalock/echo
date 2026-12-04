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
  static let findsAnywhere = String(
    localized: "Finds your Macs anywhere, not only on this network.",
    comment: "Setup: Tailscale is missing"
  )
  static let getTailscale = String(localized: "Get Tailscale", comment: "Setup: opens Tailscale's download page")
  static let noneOnline = String(
    localized: "No other Macs online yet. Sign in to the same account on each.",
    comment: "Setup: Tailscale found no Mac online"
  )
  static let openTailscale = String(localized: "Open Tailscale", comment: "Setup: opens the Tailscale app")
  static let network = String(localized: "Same network", comment: "Setup: a way of finding Macs")
  static let noneYet = String(
    localized: "None yet. On the other Mac, open Echo and turn on Share this Mac.",
    comment: "Setup: no Mac sharing on this network"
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
