import EchoWire
import Foundation

/// Where the receiver writes one transfer, inside one folder of its own: a seam, the disk outside tests and a tree in
/// memory in them. Nothing is ever replaced: each thing is made new, or not at all. A file is opened again only to go
/// on with a transfer the link cut, at a path the transfer made.
public struct FileStore: Sendable {
  /// The most bytes a path takes on macOS, with the byte that ends it.
  public static let longestPath = 1024

  /// Makes a new folder; false when something is there, or it can't be made.
  public var folder: @Sendable ([String]) -> Bool
  /// Makes a new empty file and opens it; nil when something is there, or it can't be made.
  public var file: @Sendable ([String]) -> FileWrite?
  /// Opens a file made earlier to add to it, cut back to its first `length` bytes; nil when no file of at least that
  /// many is there, or it can't be opened.
  public var reopen: @Sendable (_ path: [String], _ length: UInt64) -> FileWrite?
  /// Opens a file made earlier to read it from its start; nil when no file is there, or it can't be opened.
  public var read: @Sendable ([String]) -> FileRead?
  /// Makes a new link holding a path; false when something is there, or it can't be made.
  public var link: @Sendable (_ path: [String], _ target: String) -> Bool
  /// Leaves a file or folder as it came, once everything in it is written: whether a file may be run, and when it
  /// changed. False when that couldn't be set.
  public var settle: @Sendable (_ path: [String], _ item: FileItem, _ changed: UInt64) -> Bool
  /// Throws everything away.
  public var discard: @Sendable () -> Void

  /// Creates a store from its parts.
  ///
  /// - Parameters:
  ///   - folder: Makes a folder.
  ///   - file: Makes a file.
  ///   - reopen: Opens a file made earlier to add to it.
  ///   - read: Opens a file made earlier to read it.
  ///   - link: Makes a link.
  ///   - settle: Leaves an item as it came.
  ///   - discard: Throws everything away.
  public init(
    folder: @escaping @Sendable ([String]) -> Bool,
    file: @escaping @Sendable ([String]) -> FileWrite?,
    reopen: @escaping @Sendable ([String], UInt64) -> FileWrite?,
    read: @escaping @Sendable ([String]) -> FileRead?,
    link: @escaping @Sendable ([String], String) -> Bool,
    settle: @escaping @Sendable ([String], FileItem, UInt64) -> Bool,
    discard: @escaping @Sendable () -> Void
  ) {
    self.folder = folder
    self.file = file
    self.reopen = reopen
    self.read = read
    self.link = link
    self.settle = settle
    self.discard = discard
  }

  /// Whether a path fits in what macOS takes, inside a folder: one longer can't be made, and says so as a write that
  /// failed.
  ///
  /// - Parameters:
  ///   - folder: The folder's own path.
  ///   - path: The names under it.
  /// - Returns: Whether it fits.
  public static func fits(_ folder: String, _ path: [String]) -> Bool {
    let bytes = path.reduce(folder.utf8.count) { $0 + 1 + $1.utf8.count }
    return bytes < longestPath
  }
}
