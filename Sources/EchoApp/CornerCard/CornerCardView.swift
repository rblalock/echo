import AppKit
import EchoUI
import SwiftUI

/// A corner card on an AppKit view. It stands over the whole room a card may take in its corner, which changes only
/// with the area under it, so the card inside changes shape from that corner as SwiftUI animates it; and it takes
/// clicks only over the card itself, so what is under the rest of the room gets them. With no card it hides once the
/// last has faded, so nothing of it is left over the picture to take the pointer. The card is measured by a
/// controller, as only a controller measures SwiftUI in a given room.
final class CornerCardView: NSView {
  // How long after its card goes the empty corner hides: twice the fade, so its last frames are drawn first.
  private static let faded = Duration.seconds(Motion.cardReshape * 2)

  private let card = NSHostingController(rootView: CornerCardCorner(state: nil, primary: {}, cancel: {}))
  // The card alone, measured apart: the corner on screen fills its room, so it can't say the card's size.
  private let measure = NSHostingController(
    rootView: CornerCard(state: CornerCardState(line: "", mark: .going), primary: {}, cancel: {})
  )
  private let hosted: NSView
  private let pause: (Duration) async throws -> Void
  private var shown: CornerCardState?
  private var area = CGRect.zero
  private var hiding: Task<Void, Never>?

  /// Whether a card shows.
  var isShown: Bool {
    shown != nil
  }

  /// Where the card shows, in the superview, while one does: its size in the room the area leaves it, in the room's
  /// corner.
  private(set) var cardFrame = CGRect.zero

  /// Creates the corner, empty and hidden.
  ///
  /// - Parameter pause: Waits out a card's fade before the empty corner hides; the real clock unless given.
  init(pause: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
    hosted = card.view
    self.pause = pause
    super.init(frame: .zero)
    isHidden = true
    card.sizingOptions = []
    card.safeAreaRegions = []
    measure.sizingOptions = []
    measure.safeAreaRegions = []
    addSubview(hosted)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  // Set to the bounds rather than by an autoresizing mask, which rounds a fractional frame a little further off each
  // time.
  override func resizeSubviews(withOldSize oldSize: NSSize) {
    hosted.frame = bounds
  }

  // Only the card takes a click: the rest of the room, and an empty or fading corner, leave it to what is under them.
  override func hitTest(_ point: NSPoint) -> NSView? {
    isShown && cardFrame.contains(point) ? super.hitTest(point) : nil
  }

  /// Shows `state`, or fades the card away with none.
  ///
  /// - Parameters:
  ///   - state: What the card shows, or nil for nothing.
  ///   - primary: Performs the action named on the card.
  ///   - cancel: Cancels or dismisses what it shows.
  func show(_ state: CornerCardState?, primary: @escaping () -> Void, cancel: @escaping () -> Void) {
    if let state {
      measure.rootView = CornerCard(state: state, primary: primary, cancel: cancel)
    }
    card.rootView = CornerCardCorner(state: state, primary: primary, cancel: cancel)
    // Said once, from here: the card is drawn twice, on screen and to measure it.
    if let said = state?.announcement, said != shown?.announcement {
      AccessibilityNotification.Announcement(said)
        .post()
    }
    shown = state
    measureCard()
    hiding?.cancel()
    if state == nil {
      let pause = pause
      // Unstructured: hides the empty corner once its card has faded, unless a card shows first, which cancels it.
      hiding = Task { [weak self] in
        guard (try? await pause(Self.faded)) != nil else { return }
        self?.isHidden = true
      }
    } else {
      isHidden = false
    }
  }

  /// Stands the corner in `area`, at once.
  ///
  /// - Parameter area: The area the card stands in, in the superview, from ``CornerCardPlace``.
  func place(in area: CGRect) {
    self.area = area
    frame = CornerCardPlace.roomFrame(in: area)
    measureCard()
  }

  private func measureCard() {
    guard isShown else {
      cardFrame = .zero
      return
    }
    let size = measure.sizeThatFits(in: CornerCardPlace.room(in: area))
    cardFrame = CornerCardPlace.frame(size: size, in: area)
  }
}
