import EchoUI

/// A visit as the main window shows it: which Mac it is and which visit, what it shows, whether the Mac let this one
/// in and whether the visit ended, whether its picture has the card, and how many times a click on the picture while
/// watching asked Control to bounce.
struct VisitShown: Equatable {
  /// The address of the Mac visited, kept after the visit ended until it is closed.
  let address: String
  /// The Mac visited, by its ``ListedMac/choiceID`` as the visit began, which stays as a look finds it elsewhere.
  let choiceID: String
  /// Which visit it is: a new one, or the same Mac opened again, counts anew.
  let serial: Int
  /// What it shows.
  let chrome: ViewerChromeState
  /// Whether the Mac let this one in: connected, or reconnecting after it did.
  let letIn: Bool
  /// Whether the visit ended, and shows how.
  let ended: Bool
  /// Whether its picture has the card.
  let onStage: Bool
  /// Bumped by a click on the picture while watching.
  let pulse: Int
}
