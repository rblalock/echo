/// What an item on this Mac's disk is, as a transfer reads it, without following a link.
public enum FileLook: Sendable, Equatable {
  /// A file of `size` bytes; `runs` when any of its execute bits is set. `changed` is in seconds since 1970.
  case file(size: UInt64, runs: Bool, changed: UInt64)
  /// A folder.
  case folder(changed: UInt64)
  /// A link, and the path it holds, as written.
  case link(to: String, changed: UInt64)
  /// A device, a pipe or a socket: never sent.
  case other
}
