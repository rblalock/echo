import AppKit

/// A borderless glass card floating over other windows: the menu bar panel, the approval prompt, the banner.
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
  // Whether the person clicked it since it last had the keyboard or showed.
  private var clicked = false

  /// Creates the card.
  ///
  /// - Parameters:
  ///   - content: What it shows.
  ///   - onEverySpace: Whether it shows on every Space, as the banner and the prompt must, so Stop and Allow are
  ///     never left behind on another; else it opens on the Space in use, as the menu bar panel does.
  ///   - keyboard: When it takes the keyboard.
  init(content: NSView, onEverySpace: Bool = false, keyboard: Keyboard = .always) {
    self.keyboard = keyboard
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
    contentView = content
  }

  override var canBecomeKey: Bool {
    switch keyboard {
    case .always: true
    case .afterClick: clicked
    case .never: false
    }
  }

  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown || event.type == .rightMouseDown {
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
