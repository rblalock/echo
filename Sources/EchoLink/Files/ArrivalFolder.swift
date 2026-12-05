import Foundation

/// Where files from the other Mac arrive, are kept once whole, and are shown: a seam, live on the disk and in Finder,
/// and faked in tests.
/// Everything first arrives in a folder of Echo's own, one per session or visit, which goes as it ends; what arrived
/// whole moves to Echo's kept folder before it is handed over, so an app that took it can still read it after the
/// session.
public struct ArrivalFolder: Sendable {
  /// The room left where files arrive, in bytes; nil when it can't be read.
  public var room: @Sendable () -> Int64?
  /// A new folder for one transfer, and the store that writes in it; nil when it can't be made.
  public var arrival: @Sendable () -> (store: FileStore, folder: URL)?
  /// Moves items that arrived whole into a folder of their own in Echo's kept folder, for as long as ``KeptFolder``
  /// keeps them: where each is now, moved or, when it couldn't be, where it arrived.
  public var keep: @Sendable ([URL]) -> [URL]
  /// Shows in Finder those of the items still there.
  public var reveal: @Sendable ([URL]) async -> Void
  /// Throws away everything still arriving, and kept folders past their time.
  public var clear: @Sendable () -> Void

  /// Creates the folder from its parts.
  ///
  /// - Parameters:
  ///   - room: The room left where files arrive.
  ///   - arrival: A new folder for one transfer, and its store.
  ///   - keep: Moves items that arrived whole into the kept folder.
  ///   - reveal: Shows items in Finder.
  ///   - clear: Throws away everything still arriving.
  public init(
    room: @escaping @Sendable () -> Int64?,
    arrival: @escaping @Sendable () -> (store: FileStore, folder: URL)?,
    keep: @escaping @Sendable ([URL]) -> [URL],
    reveal: @escaping @Sendable ([URL]) async -> Void,
    clear: @escaping @Sendable () -> Void
  ) {
    self.room = room
    self.arrival = arrival
    self.keep = keep
    self.reveal = reveal
    self.clear = clear
  }

  /// Nowhere to arrive: no room can be read and no folder made, so every transfer is refused, and nothing is written.
  public static var refusing: ArrivalFolder {
    ArrivalFolder(room: { nil }, arrival: { nil }, keep: { $0 }, reveal: { _ in }, clear: {})
  }
}
