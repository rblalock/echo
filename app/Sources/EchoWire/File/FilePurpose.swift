/// Why files are offered.
public enum FilePurpose: UInt8, Sendable {
  /// Dropped on the picture, at a point.
  case dropped = 1
  /// Files copied on the sending Mac, pasted on the other.
  case pastedFiles = 2
  /// A picture copied on the sending Mac, pasted on the other.
  case pastedPicture = 3
}
