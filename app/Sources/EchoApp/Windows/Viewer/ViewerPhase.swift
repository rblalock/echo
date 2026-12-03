import EchoLink
import EchoViewer

/// Where a visit to another Mac has got to, as the viewer window shows it.
enum ViewerPhase: Equatable {
  /// Reaching it.
  case connecting
  /// Both people compare this code; `matched` once the person here said it matches.
  case waiting(PairingCode, matched: Bool)
  /// In.
  case connected(Watching)
  /// The link dropped; trying again, with the last state.
  case reconnecting(Watching)
  /// It ended, and why.
  case ended(ViewerEnding)
}
