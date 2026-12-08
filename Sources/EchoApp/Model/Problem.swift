import EchoLink

/// What went wrong that the person should hear about, by kind, so the panel can offer the way forward for each.
enum Problem: Equatable, CustomStringConvertible {
  /// Sharing, this Mac's key or the paired Macs failed.
  case link(LinkError)
  /// Reopen couldn't open the new copy.
  case reopenFailed
  /// This Mac's key was made anew, so the Macs paired before must pair again.
  case pairAgain
  /// The saved list of paired Macs was lost, so the Macs paired before must pair again.
  case listLost

  /// The sentence Setup and Settings show.
  var description: String {
    switch self {
    case .link(let error): error.description
    case .reopenFailed: MenuWords.reopenFailed
    case .pairAgain: LinkError.keyMoved.description
    case .listLost: MenuWords.listLost
    }
  }
}
