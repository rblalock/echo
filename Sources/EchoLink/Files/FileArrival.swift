import EchoWire

/// How receiving a transfer ended.
public enum FileArrival: Sendable {
  /// Everything came and was written: the names of the items at the top, as they were made.
  case arrived([String])
  /// It failed, said by either Mac, and nothing was kept.
  case failed(FileFailure)
  /// The sender wouldn't take up a transfer resumed: it no longer has it, or won't send it now. Nothing was kept.
  case refused(FileRefusal)
  /// Its stream ended before done, as when the link drops or the sender goes: what was written is here, for the caller
  /// to keep or throw away.
  case cut(PartialArrival)
}
