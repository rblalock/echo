import CoreGraphics
import EchoLink
import Foundation

/// Where files the viewer drops arrive on this Mac, and what is done with them: a seam, live through `FileManager`,
/// the window server and Finder, and faked in tests.
struct Landing: Sendable {
  /// Where files arrive, one folder per session, and are kept once whole, so an app that took them can still read them
  /// after the session.
  var folder: ArrivalFolder
  /// What is under a point on this Mac's screen, in global points from the top left.
  var spot: @Sendable (CGPoint) -> DropSpot
  /// Moves items into a folder, each under a free name, never replacing anything: the first one's name as it was
  /// saved, or nil when it couldn't be.
  var save: @Sendable (_ items: [URL], _ folder: URL) -> String?
  /// Moves the folder of a drop the link cut out of the session's folder, so it outlasts the session: the store that
  /// writes there now and where it is, or nil when it couldn't be moved.
  var hold: @Sendable (URL) -> (store: FileStore, folder: URL)?
  /// Moves a held drop's folder into the session's folder, to go on there as one of its own: the store that writes
  /// there now and where it is, or nil when it couldn't be moved.
  var adopt: @Sendable (URL) -> (store: FileStore, folder: URL)?
}
