import CoreGraphics

/// Where the guide's card sits: beside System Settings' window, tops aligned, or at the screen's left while it shows
/// none; and how it gets there from where it is. Pure geometry, in AppKit's coordinates.
enum GuidePlacement {
  /// The card's gap from System Settings' window, as between two windows placed side by side.
  static let gap: CGFloat = 16
  /// The card's gap from the screen's left edge when it can't sit beside System Settings.
  static let sideGap: CGFloat = 40
  /// How far, in points, a place may be for the card to take it at once: a window dragged moves a few points a frame,
  /// so the card keeps up; farther, as after System Settings zooms, it glides.
  static let jump: CGFloat = 24
  /// How far, in points, System Settings must move before the card follows, so rounding never makes it shiver.
  static let slack: CGFloat = 1

  /// How the card gets to its place.
  enum Move: Equatable {
    /// It is there.
    case stay
    /// It takes the place at once.
    case jump
    /// It glides there.
    case glide
  }

  /// Where the card's frame starts beside System Settings' window, tops aligned: at its right where the screen leaves
  /// room, else at its left, else at the screen's left edge, over System Settings' sidebar rather than its list;
  /// always within the screen.
  ///
  /// - Parameters:
  ///   - card: The card's size.
  ///   - settings: System Settings' window frame.
  ///   - visible: The visible frame of the screen holding most of it.
  /// - Returns: The card's origin.
  static func beside(card: CGSize, settings: CGRect, visible: CGRect) -> CGPoint {
    let right = settings.maxX + gap
    let left = settings.minX - gap - card.width
    let x =
      if right + card.width <= visible.maxX {
        right
      } else if left >= visible.minX {
        left
      } else {
        visible.minX + sideGap
      }
    return within(CGPoint(x: x, y: settings.maxY - card.height), card: card, visible: visible)
  }

  /// Where the card's frame starts while System Settings shows no window: at the screen's left, halfway down.
  ///
  /// - Parameters:
  ///   - card: The card's size.
  ///   - visible: The screen's visible frame.
  /// - Returns: The card's origin.
  static func aside(card: CGSize, visible: CGRect) -> CGPoint {
    within(CGPoint(x: visible.minX + sideGap, y: visible.midY - card.height / 2), card: card, visible: visible)
  }

  /// How the card goes from where it is to its place.
  ///
  /// - Parameters:
  ///   - from: The card's origin now.
  ///   - to: Its place.
  /// - Returns: Stay under ``slack``, jump within ``jump``, else glide.
  static func move(from: CGPoint, to: CGPoint) -> Move {
    let distance = hypot(to.x - from.x, to.y - from.y)
    return if distance < slack {
      .stay
    } else if distance <= jump {
      .jump
    } else {
      .glide
    }
  }

  private static func within(_ origin: CGPoint, card: CGSize, visible: CGRect) -> CGPoint {
    CGPoint(
      x: min(max(origin.x, visible.minX), visible.maxX - card.width),
      y: min(max(origin.y, visible.minY), visible.maxY - card.height)
    )
  }
}
