/// What the menu bar, Setup, Settings, the main window, the prompt and the banner ask of the app.
enum EchoAction: Equatable {
  /// Turns sharing on or off.
  case share(Bool)
  /// The prompt's "Let it control this Mac".
  case letControl(Bool)
  /// The prompt's "Remember this Mac".
  case remember(Bool)
  /// The person allowed the Mac showing this code.
  case allow(code: String)
  /// The person didn't.
  case decline(code: String)
  /// Ends the session of the Mac using this one.
  case endSession
  /// Forgets a paired Mac, by its row's id.
  case forget(id: String)
  /// This Mac no longer opens a Mac as paired, by its row's id.
  case forgetOpened(id: String)
  /// Keeps the name and icon chosen for one of the other Macs, by its ``ListedMac/choiceID``.
  case keepLook(MacLook, id: String)
  /// Keeps the name and icon chosen for this Mac, which the other Macs are told from their next connection.
  case keepThisMacLook(MacLook)
  /// The person read that the Macs paired before must pair again, and put it away.
  case pairAgainSeen
}
