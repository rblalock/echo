import EchoLink

/// When this Mac says that the Macs paired before must pair again.
enum PairAgain {
  /// What a launch starts saying, if anything: that this Mac's key was made anew, which also ends a list saved with
  /// the old one, else that the saved list was lost.
  ///
  /// - Parameters:
  ///   - keyMoved: Whether this Mac's key was made anew in place of one Macs were paired with.
  ///   - loss: Why the saved list was given up, if it was.
  /// - Returns: The problem to say, or nil.
  static func starts(keyMoved: Bool, loss: ListLoss?) -> Problem? {
    if keyMoved {
      return .pairAgain
    }
    return loss == nil ? nil : .listLost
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
