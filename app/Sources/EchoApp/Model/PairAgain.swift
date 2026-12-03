/// When this Mac says that the Macs paired before must pair again.
enum PairAgain {
  /// Whether a launch starts saying it: this Mac's key was made anew and the list paired with the old one was lost
  /// with it. A Mac that never had a list has no Mac to pair again.
  ///
  /// - Parameters:
  ///   - keyMoved: Whether this Mac's key was made anew.
  ///   - listLost: Whether the saved list couldn't be read and was set aside.
  /// - Returns: Whether to start saying it.
  static func starts(keyMoved: Bool, listLost: Bool) -> Bool {
    keyMoved && listLost
  }

  /// Whether it is still said: across launches until a Mac is paired, so the reason for an empty list is never lost.
  ///
  /// - Parameters:
  ///   - owed: Whether it was being said.
  ///   - paired: How many Macs are paired now.
  /// - Returns: Whether to go on saying it.
  static func stays(_ owed: Bool, paired: Int) -> Bool {
    owed && paired == 0
  }
}
