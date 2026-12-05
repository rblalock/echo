import CoreGraphics
import EchoUI

/// The note on the shared Mac when the other Mac clicks one of Echo's own windows: what it says, whether a click shows
/// it, and where it goes.
enum GuardNotePresenter {
  /// The note.
  ///
  /// - Parameter name: This Mac's name, as other Macs see it.
  /// - Returns: What the note draws.
  static func note(thisMac name: String) -> GuardNoteState {
    GuardNoteState(title: GuardNoteWords.title, detail: GuardNoteWords.detail(name))
  }

  /// Whether a click shows the note: not again while it still holds, so clicking on shows it at most once every few
  /// seconds.
  ///
  /// - Parameter last: How long ago it last showed; nil if it never has.
  /// - Returns: Whether to show it.
  static func shows(since last: Duration?) -> Bool {
    last.map { $0 >= Motion.guardNoteHold } ?? true
  }

  /// A point from Quartz, whose origin is the top left of the main display, in AppKit's screen coordinates, whose
  /// origin is its bottom left.
  ///
  /// - Parameters:
  ///   - point: The point, as an event gives it.
  ///   - mainHeight: The main display's height.
  /// - Returns: The same point for AppKit.
  static func screenPoint(_ point: CGPoint, mainHeight: CGFloat) -> CGPoint {
    CGPoint(x: point.x, y: mainHeight - point.y)
  }

  /// Where the note goes: centred on the window clicked when it fits inside, else just below it or just above,
  /// on the screen and never over a card the person may need, such as the prompt's Allow or the banner's Stop; at the
  /// bottom of the screen when nowhere near it is free.
  ///
  /// - Parameters:
  ///   - size: The note's size.
  ///   - window: The frame of the window clicked.
  ///   - visible: The visible frame of its screen.
  ///   - clear: The frames to stay off.
  /// - Returns: The note's frame.
  static func frame(_ size: CGSize, near window: CGRect, within visible: CGRect, clear: [CGRect]) -> CGRect {
    let gap = ApprovalLayout.guardNoteGap
    let x = min(max(window.midX - size.width / 2, visible.minX + gap), visible.maxX - gap - size.width)
    let centred = CGRect(x: x, y: window.midY - size.height / 2, width: size.width, height: size.height)
    let below = CGRect(x: x, y: window.minY - gap - size.height, width: size.width, height: size.height)
    let above = CGRect(x: x, y: window.maxY + gap, width: size.width, height: size.height)
    let inside = window.insetBy(dx: gap, dy: gap)
      .contains(centred)
    let places = inside ? [centred, below, above] : [below, above]
    let free = places.first { place in
      visible.contains(place) && !clear.contains { $0.intersects(place) }
    }
    return free
      ?? CGRect(
        x: visible.midX - size.width / 2,
        y: visible.minY + gap,
        width: size.width,
        height: size.height
      )
  }
}
