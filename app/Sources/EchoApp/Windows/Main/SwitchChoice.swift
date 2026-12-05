/// What picking a row does while a visit is open: picking its own Mac changes nothing; another Mac is asked about once
/// the Mac open let this one in, and before that the attempt gives way quietly; once a visit has ended, the row is
/// simply chosen. "Add a Mac…" never takes the place of a Mac that let this one in.
enum SwitchChoice: Equatable {
  /// Choose the row.
  case choose
  /// End the visit still connecting, then choose the row.
  case leaveAndChoose
  /// Ask before leaving the Mac open for the one picked.
  case ask
  /// Nothing changes.
  case stay

  /// What picking `picked` does.
  ///
  /// - Parameters:
  ///   - picked: The row picked.
  ///   - isVisited: Whether it is the Mac the visit is to.
  ///   - visit: The visit open, if any.
  /// - Returns: What it does.
  static func of(_ picked: Chosen, isVisited: Bool, visit: VisitShown?) -> SwitchChoice {
    guard let visit, !visit.ended else {
      return .choose
    }
    if isVisited {
      return .stay
    }
    guard visit.letIn else {
      return .leaveAndChoose
    }
    return picked == .add ? .stay : .ask
  }
}
