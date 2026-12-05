import CoreGraphics
import EchoLink
import EchoWire
import Foundation

/// This Mac's input as a session uses it: a seam, live through `CGEvent` and faked in tests.
struct Posting: Sendable {
  /// Posts one message from the viewer, after those before it; never waits.
  var post: @Sendable (InputMessage) -> Void
  /// The picture now shows this display, which positions are fractions of.
  var show: @Sendable (_ display: UInt32) -> Void
  /// Whether Echo may control this Mac.
  var mayControl: @Sendable () -> Bool
  /// Where a point the viewer sent is on this Mac's screen, on the display shown; nil when none is.
  var point: @Sendable (_ x: UInt16, _ y: UInt16) async -> CGPoint?
  /// Drops files at a point ``point`` gave, as a person's drag would, in turn with the input, which waits for it, and
  /// only while it is on the display shown: whether the place there took them.
  var drop: @Sendable (_ files: [URL], _ point: CGPoint) async -> Bool
  /// What was copied on this Mac since the last look, read only where macOS doesn't ask: text, and files or a picture
  /// only when they are taken now; otherwise such a copy waits for a look that takes it.
  var copied: @Sendable (_ files: Bool) async -> ClipboardCopy?
  /// The files or picture handed out last go again at the next look, as they never reached the viewer; unless a newer
  /// copy was looked at since.
  var again: @Sendable () async -> Void
  /// Puts what the viewer pasted on this Mac's clipboard, for the ⌘V that follows: whether it went on.
  var copy: @Sendable (ClipboardFiles) async -> Bool
  /// What a drag on this Mac carries.
  var drags: DragLook
  /// Whether the screen is locked: now, then on every change.
  var locks: AsyncStream<Bool>
  /// Lets go of everything, stops watching, and ends `locks`.
  var finish: @Sendable () async -> Void
}
