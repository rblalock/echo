import AppKit

/// The drop panel's view: it starts one drag, of the files that just arrived, from the press posted into it, and
/// says when the drag began and how it ended. It does nothing else, and nothing a second time.
final class DropSource: NSView, NSDraggingSource {
  // The size of each file's picture under the pointer while it is dragged.
  private static let icon: CGFloat = 32

  /// Called once the drag began.
  var began: () -> Void = {}
  /// Called with what the place it was let go did: copy and the like if it took them, nothing if not.
  var ended: (NSDragOperation) -> Void = { _ in }
  private let files: [URL]
  private var started = false

  /// Creates the view.
  ///
  /// - Parameter files: The files that just arrived, the only ones it can drag.
  init(files: [URL]) {
    self.files = files
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
    true
  }

  // Drawn, so the window server routes the press here: a window clear at a point lets it through.
  override func draw(_ dirtyRect: NSRect) {
    NSColor.windowBackgroundColor.setFill()
    dirtyRect.fill()
  }

  override func mouseDown(with event: NSEvent) {
    guard !started, !files.isEmpty else {
      return
    }
    started = true
    let at = convert(event.locationInWindow, from: nil)
    let frame = NSRect(x: at.x - Self.icon / 2, y: at.y - Self.icon / 2, width: Self.icon, height: Self.icon)
    let items = files.map { file in
      let item = NSDraggingItem(pasteboardWriter: file as NSURL)
      item.setDraggingFrame(frame, contents: NSWorkspace.shared.icon(forFile: file.path(percentEncoded: false)))
      return item
    }
    let session = beginDraggingSession(with: items, event: event, source: self)
    session.animatesToStartingPositionsOnCancelOrFail = false
    began()
  }

  func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext)
    -> NSDragOperation
  {
    [.copy, .generic]
  }

  func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    ended(operation)
  }
}
