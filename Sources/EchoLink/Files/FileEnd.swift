import EchoWire

/// How a transfer ended, as the Mac that started it saw it.
public enum FileEnd: Sendable, Equatable {
  /// It arrived, and this became of it.
  case landed(FileLanding)
  /// The other Mac wouldn't take it, and nothing was sent.
  case refused(FileRefusal)
  /// Either Mac ended it, the person here by cancelling or the other Mac by a failure; nothing of it was kept.
  case failed(FileFailure)
  /// The connection, or the stream, ended under it.
  case dropped
  /// The other Mac didn't let the transfer start in time.
  case notOpened
}
