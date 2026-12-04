import Foundation

/// One file open for reading, from its start.
public struct FileRead: Sendable {
  /// The next bytes, up to the count given: fewer only at the end, none past it, nil when they couldn't be read.
  public var read: @Sendable (Int) -> Data?
  /// Done with the file.
  public var close: @Sendable () -> Void

  /// Creates a file read from its parts.
  ///
  /// - Parameters:
  ///   - read: Reads the next bytes.
  ///   - close: Closes the file.
  public init(read: @escaping @Sendable (Int) -> Data?, close: @escaping @Sendable () -> Void) {
    self.read = read
    self.close = close
  }
}
