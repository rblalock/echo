import Foundation

/// One new file open for writing.
public struct FileWrite: Sendable {
  /// Adds bytes at its end; false when they couldn't be written.
  public var write: @Sendable (Data) -> Bool
  /// Done with the file; false when it couldn't be closed.
  public var close: @Sendable () -> Bool

  /// Creates a file write from its parts.
  ///
  /// - Parameters:
  ///   - write: Writes bytes.
  ///   - close: Closes the file.
  public init(write: @escaping @Sendable (Data) -> Bool, close: @escaping @Sendable () -> Bool) {
    self.write = write
    self.close = close
  }
}
