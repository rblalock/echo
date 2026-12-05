import CoreGraphics
import EchoLink
import EchoWire
import Foundation

/// What this Mac keeps of a drop whose stream ended before its last word, for the viewer to take up: what arrived so
/// far and where it was let go, or the last word of one that had ended, which the viewer may not have heard.
enum HeldDrop: Sendable {
  /// What arrived so far, in a folder of its own outside any session's, and where the viewer let it go: the point, and
  /// what was under it then.
  case partial(PartialArrival, folder: URL, point: CGPoint?, spot: DropSpot?)
  /// It arrived and was placed, and the viewer was told so.
  case landed(FileLanding)
  /// It failed after it was accepted, said by either Mac.
  case failed(FileFailure)

  /// Throws away what arrived; the last word of one that ended holds nothing to throw away.
  func discard() {
    if case .partial(let partial, _, _, _) = self {
      partial.store.discard()
    }
  }
}
