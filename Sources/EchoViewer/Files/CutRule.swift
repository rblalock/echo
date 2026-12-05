import EchoLink
import EchoWire

/// What becomes of a transfer once its stream ended. One the other Mac took and the link cut is kept, to be taken up on
/// the next session, or at once on the same one if it still stands, but only once there, so a Mac that keeps ending
/// streams can't make this one loop; one the other Mac no longer holds, or that met no answer, goes again from the
/// start; one the session ended before the other Mac took it waits and goes from the start then. A paste isn't
/// resumable: one landing late could overwrite a newer copy on the other Mac.
enum CutRule {
  /// What to do with the transfer.
  enum Next: Equatable {
    /// It is over, so.
    case end(FileEnd)
    /// It waits for the next session: taken up, or from the start.
    case keep(resuming: Bool)
    /// It is taken up at once, on this session.
    case resumeNow
    /// It goes again from the start at once, on this session.
    case sendAgain
  }

  /// What comes next for a transfer whose stream ended.
  ///
  /// - Parameters:
  ///   - end: How the stream ended.
  ///   - resumable: Whether the transfer may be taken up: a drop, or a fetch; never a paste.
  ///   - resuming: Whether the stream took the transfer up, on this session, rather than offering it.
  ///   - sessionEnding: Whether the session is ending, as when its link dropped.
  /// - Returns: What to do.
  static func next(after end: FileEnd, resumable: Bool, resuming: Bool, sessionEnding: Bool) -> Next {
    guard resumable else {
      return .end(end == .cut ? .dropped : end)
    }
    switch end {
    case .cut where sessionEnding:
      return .keep(resuming: true)
    case .cut:
      return resuming ? .end(.dropped) : .resumeNow
    case .dropped where resuming:
      return sessionEnding ? .keep(resuming: true) : .sendAgain
    case .refused(.gone) where resuming:
      return sessionEnding ? .keep(resuming: false) : .sendAgain
    case .dropped where sessionEnding, .notOpened where sessionEnding:
      return .keep(resuming: resuming)
    case .landed, .refused, .failed, .dropped, .notOpened:
      return .end(end)
    }
  }
}
