import Foundation

/// Where the sender reads what was dropped: a seam, the disk outside tests and a tree in memory in them.
public struct FileSource: Sendable {
  /// What the item at a place is, without following a link; nil when it can't be looked at.
  public var look: @Sendable (URL) -> FileLook?
  /// The names in a folder; nil when it can't be listed.
  public var list: @Sendable (URL) -> [String]?
  /// Opens a file for reading; nil when it can't be opened.
  public var open: @Sendable (URL) -> FileRead?

  /// Creates a source from its parts.
  ///
  /// - Parameters:
  ///   - look: Looks at an item.
  ///   - list: Lists a folder.
  ///   - open: Opens a file.
  public init(
    look: @escaping @Sendable (URL) -> FileLook?,
    list: @escaping @Sendable (URL) -> [String]?,
    open: @escaping @Sendable (URL) -> FileRead?
  ) {
    self.look = look
    self.list = list
    self.open = open
  }
}
