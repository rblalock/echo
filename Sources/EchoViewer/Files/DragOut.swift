import CoreGraphics
import EchoWire

/// A press on the picture carried out of it, as a drag here takes over from the one it began there: when the press has
/// left, and what the shared Mac is sent as the drag here ends. Every end lets the button go there, so it is never left
/// down: dropped on the picture, where the pointer is, as any drag drops; anywhere else, after Escape cancels the drag
/// it carried there, over the top of its screen, so a drag Escape doesn't cancel drops on the menu bar, which takes
/// nothing, rather than wherever the pointer stopped.
public enum DragOut {
  /// How the drag here ended.
  public enum End: Equatable, Sendable {
    /// Let go over the picture, at this place on the shared Mac's display.
    case onPicture(x: UInt16, y: UInt16)
    /// Taken by a place on this Mac, or let go on nothing.
    case elsewhere
  }

  /// How far past the picture's visible edge the pointer goes before a press counts as carried out: a hand dragging
  /// inside the picture often strays a few points over its edge.
  public static let margin: CGFloat = 8
  // Escape, as macOS numbers the key.
  private static let escape: UInt16 = 53
  // The middle of the top edge, as a pointer's place: on the menu bar.
  private static let menuBar = (x: UInt16.max / 2, y: UInt16.zero)

  /// Whether the pointer has carried the press out of the picture.
  ///
  /// - Parameters:
  ///   - point: Where the pointer is.
  ///   - picture: The part of the picture that can be seen, in the same space.
  /// - Returns: Whether it is more than ``margin`` outside it.
  public static func hasLeft(_ point: CGPoint, picture: CGRect) -> Bool {
    !picture.insetBy(dx: -margin, dy: -margin)
      .contains(point)
  }

  /// What the shared Mac is sent as the drag here ends.
  ///
  /// - Parameter end: How it ended.
  /// - Returns: The input, in order.
  public static func messages(for end: End) -> [InputMessage] {
    switch end {
    case .onPicture(let x, let y):
      return letGo(at: x, y)
    case .elsewhere:
      let keys = [true, false].compactMap { down in Key(code: escape, down: down, modifiers: []) }
      return keys.map(InputMessage.key) + letGo(at: menuBar.x, menuBar.y)
    }
  }

  // The pointer to a place with the button held, then the button up there.
  private static func letGo(at x: UInt16, _ y: UInt16) -> [InputMessage] {
    let pointer = Pointer(x: x, y: y, buttons: [.left])
    let up = Click(button: Click.primary, down: false, count: 1, x: x, y: y)
    return [pointer.map(InputMessage.pointer), up.map(InputMessage.click)].compactMap { $0 }
  }
}
