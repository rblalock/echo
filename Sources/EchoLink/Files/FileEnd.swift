import EchoWire

/// How a transfer ended, as the Mac that started it saw it.
public enum FileEnd: Sendable, Equatable {
  /// It arrived, and this became of it.
  case landed(FileLanding)
  /// The other Mac wouldn't take it, or wouldn't take it up again, and nothing more was sent.
  case refused(FileRefusal)
  /// Either Mac ended it, the person here by cancelling or the other Mac by a failure; nothing of it was kept.
  case failed(FileFailure)
  /// The stream ended after the other Mac took it and before its last word, as when the link drops: it may be taken
  /// up again where it stopped.
  case cut
  /// The connection, or the stream, ended before the other Mac took it.
  case dropped
  /// The other Mac didn't let the transfer start in time.
  case notOpened
}
