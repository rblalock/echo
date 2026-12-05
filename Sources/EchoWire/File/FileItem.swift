/// What an entry of a transfer is.
public enum FileItem: Sendable, Equatable {
  /// A file of `size` bytes, which arrive after its entry; `runs` when it may be run as a program.
  case file(size: UInt64, runs: Bool)
  /// A folder; what is inside it comes after it.
  case folder
  /// A link to another item of the transfer: `up` folders above the link's own, then down `path`.
  case link(up: UInt8, path: WirePath)
}
