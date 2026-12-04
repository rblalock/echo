import CoreGraphics
import EchoLink
import Foundation

/// Where files the viewer drops arrive on this Mac, and what is done with them: a seam, live through `FileManager`,
/// the window server and Finder, and faked in tests. Everything first arrives in a folder of Echo's own,
/// one per session, which goes when the session ends; what arrived whole moves to Echo's kept folder before it is
/// handed over, so an app that took it can still read it after the session.
struct Landing: Sendable {
  /// The room left where files arrive, in bytes; nil when it can't be read.
  var room: @Sendable () -> Int64?
  /// A new folder for one transfer, and the store that writes in it; nil when it can't be made.
  var arrival: @Sendable () -> (store: FileStore, folder: URL)?
  /// Moves items that arrived whole into a folder of their own in Echo's kept folder, where ``Keeping`` says how long
  /// they stay: where each is now, moved or, when it couldn't be, where it arrived.
  var keep: @Sendable ([URL]) -> [URL]
  /// What is under a point on this Mac's screen, in global points from the top left.
  var spot: @Sendable (CGPoint) -> DropSpot
  /// Moves items into a folder, each under a free name, never replacing anything: the first one's name as it was
  /// saved, or nil when it couldn't be.
  var save: @Sendable (_ items: [URL], _ folder: URL) -> String?
  /// Shows in Finder those of the items still there.
  var reveal: @Sendable ([URL]) async -> Void
  /// Throws away everything still arriving, and kept drops past their time.
  var clear: @Sendable () -> Void
}
