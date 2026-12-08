/// Why the saved list of paired Macs was given up at launch, so the Macs paired before must pair again.
public enum ListLoss: Equatable, Sendable {
  /// It was there but couldn't be trusted: damaged, signed with another key, or older than the newest saved.
  case damaged
  /// It was gone, though a list had been saved.
  case missing
}
