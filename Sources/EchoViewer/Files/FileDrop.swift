import EchoLink
import EchoWire
import Foundation

/// Files the person dropped on the picture, and where; or files or a picture they pasted.
public struct FileDrop: Sendable {
  /// The files and folders, on this Mac.
  public var files: [URL]
  /// Where they were let go, across the shown display, as a pointer's; 0 unless dropped.
  public var x: UInt16
  /// Where they were let go, down the shown display, as a pointer's; 0 unless dropped.
  public var y: UInt16
  /// Why they go: dropped, or pasted.
  public var purpose: FilePurpose
  /// Where they are read, when not from the disk: a copied picture's bytes.
  public var source: FileSource?
  /// How many items dropped with them never reached this Mac, as an app that promised them didn't hand them over.
  public var missed: Int
  /// Called once its transfer is over, however it went: to remove copies made for it, as of promised files.
  public var finished: @Sendable () -> Void
  // The paste whose ⌘V waits for it, by its number; nil for a drop.
  var hold: Int?

  /// Creates a drop.
  ///
  /// - Parameters:
  ///   - files: The files and folders.
  ///   - x: Across the shown display.
  ///   - y: Down the shown display.
  ///   - purpose: Why they go.
  ///   - source: Where they are read, when not from the disk.
  ///   - missed: How many items dropped with them never reached this Mac.
  ///   - finished: Called once its transfer is over.
  public init(
    files: [URL],
    x: UInt16,
    y: UInt16,
    purpose: FilePurpose = .dropped,
    source: FileSource? = nil,
    missed: Int = 0,
    finished: @escaping @Sendable () -> Void = {}
  ) {
    self.files = files
    self.x = x
    self.y = y
    self.purpose = purpose
    self.source = source
    self.missed = missed
    self.finished = finished
  }
}
