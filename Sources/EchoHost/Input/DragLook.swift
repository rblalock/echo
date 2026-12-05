import Foundation

/// The drag pasteboard as a session reads it: what a drag on this Mac carries. Read only when the viewer presses its
/// primary button, for the count to compare with, and when its pointer then leaves the picture: a seam, live through
/// `NSPasteboard` and faked in tests.
struct DragLook: Sendable {
  /// What the drag pasteboard names now.
  struct Named: Sendable, Equatable {
    /// Its change count: a drag begun since a press changes it.
    var count: Int
    /// The file URLs it names, in its order; what else it carries, as text or a web link, isn't offered.
    var files: [URL]
    /// How many of its items are promised files, which name nothing to fetch.
    var promises: Int
  }

  /// The change count now.
  var count: @Sendable () async -> Int
  /// What it names now.
  var named: @Sendable () async -> Named
}
