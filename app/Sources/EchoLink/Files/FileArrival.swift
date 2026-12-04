import EchoWire

/// How receiving a transfer ended.
public enum FileArrival: Sendable, Equatable {
  /// Everything came and was written: the names of the items at the top, as they were made.
  case arrived([String])
  /// It failed, said by either Mac, and nothing was kept.
  case failed(FileFailure)
  /// The sender, or the connection, went before done, and nothing was kept.
  case dropped
}
