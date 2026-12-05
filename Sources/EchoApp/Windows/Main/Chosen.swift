/// The row the person chose in the sidebar, kept by what stays the same wherever a look finds a Mac.
enum Chosen: Equatable {
  /// A Mac, by its ``ListedMac/choiceID``.
  case mac(choiceID: String)
  /// Add a Mac.
  case add
}
