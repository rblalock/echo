import AppKit
import EchoUI

/// A borderless glass card floating over other windows: the menu bar panel, the approval prompt, the banner, the guide
/// and the guard note.
///
/// The window is larger than its card by ``CardLayout/room``, so the glass's shadow fades out inside it rather than
/// being cut off square. Its card is placed and read through ``card``, never through the window's frame.
final class CardWindow: NSPanel {
  /// When a card takes the keyboard.
  enum Keyboard {
    /// As it opens, as the menu bar panel's arrows need.
    case always
    /// Only once the person clicks it, and until it gives the keyboard up or goes: the prompt, so a Return typed
    /// elsewhere can never allow a Mac, however AppKit hands the keyboard on.
    case afterClick
    /// Never: the banner, with only Stop.
    case never
  }

  private let keyboard: Keyboard
  // The room around the card inside the window, on each side.
  private let room: NSEdgeInsets
  // Whether the person clicked it since it last had the keyboard or showed.
  private var clicked = false

  /// Whether the card is put away: on the screen but unseen, as the menu bar panel waits between openings, taking no
  /// click, no keyboard and nothing from accessibility. AppKit would otherwise make it key when another of Echo's
  /// windows closed, and an invisible panel would take arrows and Return.
  var isPutAway = false {
    didSet {
      ignoresMouseEvents = isPutAway
    }
  }

  /// Creates the card.
  ///
  /// - Parameters:
  ///   - content: What it shows.
  ///   - onEverySpace: Whether it shows on every Space, as the banner and the prompt must, so Stop and Allow are
  ///     never left behind on another; else it opens on the Space in use, as the menu bar panel does.
  ///   - keyboard: When it takes the keyboard.
  ///   - top: The room above the card: ``CardLayout/room`` unless less is free, as under the menu bar, where room
  ///     reaching into it would cover the glyphs and take their clicks.
  init(content: NSView, onEverySpace: Bool = false, keyboard: Keyboard = .always, top: CGFloat = CardLayout.room) {
    self.keyboard = keyboard
    room = NSEdgeInsets(top: top, left: CardLayout.room, bottom: CardLayout.room, right: CardLayout.room)
    super.init(
      contentRect: .zero,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: true
    )
    isOpaque = false
    backgroundColor = .clear
    // No window shadow: on macOS 26 it brings a hairline rim around the window's rectangle, which shows as square
    // corners outside the card's rounded ones. The card's Liquid Glass draws its own edge.
    hasShadow = false
    level = .statusBar
    let space: NSWindow.CollectionBehavior = onEverySpace ? .canJoinAllSpaces : .moveToActiveSpace
    collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary, space]
    isReleasedWhenClosed = false
    let holder = Holder(room: room)
    holder.addSubview(content)
    contentView = holder
  }

  /// Where the card is on the screen; empty, at the window's place, while the window has no size yet.
  var card: NSRect {
    NSRect(
      x: frame.minX + room.left,
      y: frame.minY + room.bottom,
      width: max(frame.width - room.left - room.right, 0),
      height: max(frame.height - room.top - room.bottom, 0)
    )
  }

  /// Whether a click in this window landed on the card rather than in the room around it.
  ///
  /// - Parameter event: The click.
  /// - Returns: Whether it is on the card.
  func holds(_ event: NSEvent) -> Bool {
    event.window === self && card.contains(convertPoint(toScreen: event.locationInWindow))
  }

  /// Puts the card at a place on the screen.
  ///
  /// - Parameters:
  ///   - card: Where the card goes.
  ///   - display: Whether to draw it at once.
  func setCard(_ card: NSRect, display: Bool) {
    setFrame(frame(around: card), display: display)
  }

  /// Moves the card, keeping its size.
  ///
  /// - Parameter origin: The card's new bottom left corner.
  func setCardOrigin(_ origin: NSPoint) {
    setFrameOrigin(self.origin(around: origin))
  }

  /// Resizes the card around content that changed size, as ``NSWindow/fit(_:keepingRight:over:)`` does a window.
  ///
  /// - Parameters:
  ///   - size: The card's new size.
  ///   - keepingRight: Whether the right edge stays, else the left.
  ///   - duration: The content's motion, in seconds.
  func fitCard(_ size: NSSize, keepingRight: Bool = false, over duration: Double) {
    let window = NSSize(width: size.width + room.left + room.right, height: size.height + room.top + room.bottom)
    fit(window, keepingRight: keepingRight, over: duration)
  }

  /// The window's origin for a card whose bottom left corner is here.
  ///
  /// - Parameter card: The card's bottom left corner.
  /// - Returns: The window's.
  func origin(around card: NSPoint) -> NSPoint {
    NSPoint(x: card.x - room.left, y: card.y - room.bottom)
  }

  // The window's frame around a card at this place.
  private func frame(around card: NSRect) -> NSRect {
    NSRect(
      x: card.minX - room.left,
      y: card.minY - room.bottom,
      width: card.width + room.left + room.right,
      height: card.height + room.top + room.bottom
    )
  }

  // Lays its one view out inside the room at every size. Resizing by a mask instead started the view at a negative
  // size, inside a window that has none until it is placed, and the card never drew.
  private final class Holder: NSView {
    private let room: NSEdgeInsets

    init(room: NSEdgeInsets) {
      self.room = room
      super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
      nil
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
      let width = max(bounds.width - room.left - room.right, 0)
      let height = max(bounds.height - room.top - room.bottom, 0)
      for view in subviews {
        view.frame = NSRect(x: room.left, y: room.bottom, width: width, height: height)
      }
    }
  }

  override var canBecomeKey: Bool {
    guard !isPutAway else {
      return false
    }
    return switch keyboard {
    case .always: true
    case .afterClick: clicked
    case .never: false
    }
  }

  // Put away, nothing in it is offered to accessibility: VoiceOver could otherwise reach and press its controls.
  override func accessibilityChildren() -> [Any]? {
    isPutAway ? [] : super.accessibilityChildren()
  }

  override func sendEvent(_ event: NSEvent) {
    // Only a click on the card itself: one in the shadow around it is a click beside the card.
    if event.type == .leftMouseDown || event.type == .rightMouseDown, holds(event) {
      clicked = true
    }
    super.sendEvent(event)
  }

  override func resignKey() {
    super.resignKey()
    clicked = false
  }

  override func orderOut(_ sender: Any?) {
    clicked = false
    super.orderOut(sender)
  }
}
