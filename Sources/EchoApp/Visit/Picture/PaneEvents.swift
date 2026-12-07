import AppKit
import EchoUI
import EchoWire

/// What the picture pane tells whoever runs its visits: the viewport to ask the picture at, what the person does on it,
/// and files dragged and dropped on it.
struct PaneEvents {
  /// The picture's viewport, whenever its pixels change.
  var resized: (Viewport) -> Void
  /// What the person does on the pane: the control shortcut, and the card's Cancel.
  var event: (ViewerEvent) -> Void
  /// Files dragged over the picture, with whether they are over it; answers whether they would go there.
  var dragging: (Bool) -> Bool
  /// The drag left or ended.
  var dragEnded: () -> Void
  /// What was let go on the picture, and where.
  var dropped: (NSPasteboard, UInt16, UInt16) -> Void
  /// A click on the picture, or a key, while only watching.
  var watchingInput: () -> Void

  /// Nothing to tell, before a visit's runner is attached.
  static let none = PaneEvents(
    resized: { _ in },
    event: { _ in },
    dragging: { _ in false },
    dragEnded: {},
    dropped: { _, _, _ in },
    watchingInput: {}
  )
}
