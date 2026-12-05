import EchoLink

extension VisitShown {
  /// Whether `mac` is the Mac visited: by what stays the same wherever a look finds it, or by its address, as for a
  /// Mac paired during the visit, whose key the visit began without.
  ///
  /// - Parameter mac: A Mac listed.
  /// - Returns: Whether it is the one visited.
  func visits(_ mac: ListedMac) -> Bool {
    mac.choiceID == choiceID || mac.id == address
  }
}
