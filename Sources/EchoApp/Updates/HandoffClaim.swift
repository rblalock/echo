import Foundation

/// What a copy opened with an update's identifier is to that update, as the handshake's files say. The argument counts
/// only while the handoff it names is under way for this very copy: the pending install beside it is the one named,
/// its new copy is the one installed, and no copy has said it is launching yet. Anything else, such as macOS reopening
/// Echo at login with the argument it was last opened with, starts as any copy.
nonisolated enum HandoffClaim: Equatable {
  /// No handoff waits for this copy: it starts as any copy does.
  case ordinary
  /// This copy is the one the handoff opened: it registers, and takes over once ready.
  case takeOver
  /// The handoff named gave up on this copy, which opened too late: it quits.
  case late

  /// The claim of a copy opened with `asked`.
  ///
  /// - Parameters:
  ///   - asked: The install the copy was opened to finish.
  ///   - underWay: The install pending beside the copy, if one is.
  ///   - swapped: Whether that install's new copy is the one installed.
  ///   - withdrawn: Whether the old copy gave up on its launch.
  ///   - registered: Whether a copy already said it is launching for it.
  /// - Returns: The claim.
  static func of(asked: UUID, underWay: UUID?, swapped: Bool, withdrawn: Bool, registered: Bool) -> Self {
    guard underWay == asked else { return .ordinary }
    if withdrawn { return .late }
    return swapped && !registered ? .takeOver : .ordinary
  }
}
