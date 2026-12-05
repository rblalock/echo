import AppKit
import EchoUI

/// Keeps the guide's card beside System Settings' window and shows the ghost into its list. System Settings may take a
/// moment to open: the card shows once it can sit beside it, or at the screen's left should no window come. It moves
/// with the window after, every frame while a mouse button is down, as the person drags System Settings. It runs only
/// while the guide is open.
final class GuideDock {
  /// How often the card looks for System Settings' window: 8 times a second, so it keeps up with a window moved.
  static let look = Duration.milliseconds(125)
  /// How often while a mouse button is down: a frame of a 60 Hz display, so the card moves with a window dragged.
  static let closeLook = Duration.seconds(1.0 / 60)
  /// Looks the card waits for System Settings to show a window before showing at the screen's left: 2 s, as a cold
  /// System Settings takes over a second.
  static let openPatience = 16
  /// Looks without System Settings' window, once it had one, before the guide closes: 1 s, longer than a list
  /// changing takes.
  static let patience = 8
  /// Looks the ghost waits once the card sits beside System Settings, or its shape changed: 1 s, so the list is drawn
  /// before the ghost points into it.
  static let ghostPatience = 8

  private let card: CardWindow
  private let ghost: DragGhost
  private let settingsFrame: @MainActor () -> CGRect?
  private let mouseDown: @MainActor () -> Bool
  private let showsGhost: @MainActor () -> Bool
  private let placed: @MainActor () -> Void
  private let lost: @MainActor () -> Void
  private let looked: @MainActor () -> Void
  private var following: Task<Void, Never>?
  private var isPlaced = false
  private var hadWindow = false
  private var missed = 0
  private var settled = 0

  /// Creates the dock, idle until ``start()``.
  ///
  /// - Parameters:
  ///   - card: The guide's window.
  ///   - ghost: The ghost.
  ///   - settingsFrame: Where System Settings' window is.
  ///   - mouseDown: Whether a mouse button is down now.
  ///   - showsGhost: Whether the guide wants the ghost now.
  ///   - placed: Called once the card has its first place, to show it.
  ///   - lost: Called once System Settings, which had a window, shows none: closed or quit.
  ///   - looked: Called at every look.
  init(
    card: CardWindow,
    ghost: DragGhost,
    settingsFrame: @escaping @MainActor () -> CGRect? = SystemSettingsWindow.frame,
    mouseDown: @escaping @MainActor () -> Bool = { NSEvent.pressedMouseButtons != 0 },
    showsGhost: @escaping @MainActor () -> Bool,
    placed: @escaping @MainActor () -> Void,
    lost: @escaping @MainActor () -> Void,
    looked: @escaping @MainActor () -> Void
  ) {
    self.card = card
    self.ghost = ghost
    self.settingsFrame = settingsFrame
    self.mouseDown = mouseDown
    self.showsGhost = showsGhost
    self.placed = placed
    self.lost = lost
    self.looked = looked
  }

  /// Starts following, from no place.
  func start() {
    stop()
    // Unstructured: the dock's looks, kept and cancelled by `stop()`, which the guide calls as it closes.
    following = Task { [weak self] in
      var looks = 0
      var sinceLook = Duration.zero
      while !Task.isCancelled {
        let close = self?.isPlaced == true && self?.mouseDown() == true
        let step = close ? Self.closeLook : Self.look - sinceLook
        do {
          try await Task.sleep(for: step)
        } catch {
          return
        }
        guard let self else {
          return
        }
        sinceLook += step
        guard sinceLook >= Self.look else {
          keepUp()
          continue
        }
        sinceLook = .zero
        looks += 1
        lookOnce(waited: looks >= Self.openPatience)
      }
    }
  }

  /// Stops following and hides the ghost.
  func stop() {
    following?.cancel()
    following = nil
    ghost.hide()
    isPlaced = false
    hadWindow = false
    missed = 0
    settled = 0
  }

  /// A new shape of the guide: the ghost waits its moment again and its loops start over.
  func restartGhost() {
    settled = 0
    ghost.restart()
  }

  // Between looks, with a mouse button down: the card keeps to System Settings' window, nothing else.
  private func keepUp() {
    guard isPlaced, let settings = settingsFrame() else {
      return
    }
    follow(settings)
  }

  private func lookOnce(waited: Bool) {
    looked()
    let settings = settingsFrame()
    defer {
      demonstrate(settings)
    }
    guard let settings else {
      if hadWindow {
        missed += 1
        if missed >= Self.patience {
          lost()
        }
      } else if waited, !isPlaced, let screen = NSScreen.main {
        card.setCardOrigin(GuidePlacement.aside(card: card.card.size, visible: screen.visibleFrame))
        isPlaced = true
        placed()
      }
      return
    }
    missed = 0
    hadWindow = true
    guard isPlaced else {
      card.setCardOrigin(origin(beside: settings))
      isPlaced = true
      placed()
      return
    }
    follow(settings)
  }

  private func follow(_ settings: CGRect) {
    let place = origin(beside: settings)
    switch GuidePlacement.move(from: card.card.origin, to: place) {
    case .stay:
      break
    case .jump:
      card.setCardOrigin(place)
    case .glide:
      NSAnimationContext.runAnimationGroup { context in
        context.duration = Motion.windowFit
        context.timingFunction = .strong
        let animator = card.animator()
        animator.setFrameOrigin(card.origin(around: place))
      }
    }
  }

  // The ghost shows a moment after the card sits beside System Settings, while the guide wants it and no button is
  // down (the person moving a window, or dragging Echo in).
  private func demonstrate(_ settings: CGRect?) {
    guard let settings, isPlaced, showsGhost(), !mouseDown() else {
      if settings == nil {
        settled = 0
      }
      return ghost.hide()
    }
    settled += 1
    ghost.show(into: settled > Self.ghostPatience ? settings : nil, from: card)
  }

  // Where the card sits beside `settings`, on the screen holding most of it.
  private func origin(beside settings: CGRect) -> CGPoint {
    let overlap = { (screen: NSScreen) in
      let shared = screen.frame.intersection(settings)
      return shared.isNull ? 0 : shared.width * shared.height
    }
    let screen = NSScreen.screens.max { overlap($0) < overlap($1) }
    let visible = screen?.visibleFrame ?? settings
    return GuidePlacement.beside(card: card.card.size, settings: settings, visible: visible)
  }
}
