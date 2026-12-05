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
}
