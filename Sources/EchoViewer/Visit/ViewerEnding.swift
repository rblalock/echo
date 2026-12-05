import EchoLink

/// Why a visit ended by itself.
public enum ViewerEnding: Equatable, Sendable {
  /// It didn't answer; `afterDrop` when it had let this one in, then two minutes of tries after a drop ran out.
  case cantReach(afterDrop: Bool)
  /// The person there said no, or didn't answer in time.
  case notApproved
  /// The other Mac still knows this one, but this one lost its pairing: asking again can't help, removing it there
  /// can.
  case lostPairing
  /// The person there ended the session.
  case stopped
  /// The Mac at that address isn't the one paired: a clean install there, or another Mac.
  case otherKey
  /// It runs another version of Echo: a newer one than this Mac's, or an older one.
  case otherVersion(newer: Bool)
  /// This Mac can't draw the picture.
  case cantDraw
  /// The person here said the codes differ, so nothing was shared.
  case codesDiffer

  /// The ending for an error.
  ///
  /// - Parameter error: Why the link ended.
  public init(_ error: LinkError) {
    switch error {
    case .declined, .refused:
      self = .notApproved
    case .forgotten:
      self = .lostPairing
    case .otherKey:
      self = .otherKey
    case .otherVersion(let newer):
      self = .otherVersion(newer: newer)
    default:
      self = .cantReach(afterDrop: false)
    }
  }
}
