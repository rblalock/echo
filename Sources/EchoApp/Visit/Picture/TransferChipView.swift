import AppKit
import EchoUI
import SwiftUI

/// The transfer card in the picture's corner, taking clicks, for its Cancel: it fades in and out as a message does,
/// follows the transfer while it shows, and how the transfer ended cross-fades in over how far it had got. The card is
/// hosted by a controller, as only a controller measures SwiftUI in a given room: a hosting view's own size is zero
/// with no sizing options, and with them the card's at its ideal width, one line high however many its words wrap to.
final class TransferChipView: NSView {
  private let card = NSHostingController(rootView: TransferChip(state: TransferState(line: "", mark: .going)) { _ in })
  private var shown = false
  // How the transfer shown stood when last drawn, so its ending cross-fades in.
  private var mark: TransferState.Mark?

  /// Creates the card, hidden.
  init() {
    super.init(frame: .zero)
    // The pane sizes the card from what it asks for in the picture's room (``size(in:)``), never the other way round.
    card.sizingOptions = []
    card.safeAreaRegions = []
    card.view.frame = bounds
    card.view.autoresizingMask = [.width, .height]
    addSubview(card.view)
    isHidden = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
  }

  /// The size the card asks for in `room`: as wide as its words need up to the room's width, and as tall as they wrap
  /// to at that width.
  ///
  /// - Parameter room: The most room the card has.
  /// - Returns: The size, in points.
  func size(in room: CGSize) -> CGSize {
    card.sizeThatFits(in: room)
  }

  /// Shows `transfer`, or fades away with none.
  ///
  /// - Parameters:
  ///   - transfer: The transfer, or nil for none.
  ///   - send: Receives the card's Cancel.
  func show(_ transfer: TransferState?, send: @escaping (ViewerEvent) -> Void) {
    if let transfer {
      if shown, let mark, mark != transfer.mark {
        crossFadeNextChange(over: Motion.crossFade)
      }
      mark = transfer.mark
      card.rootView = TransferChip(state: transfer, send: send)
    }
    let shows = transfer != nil
    guard shows != shown else {
      return
    }
    shown = shows
    if shows {
      alphaValue = 0
      isHidden = false
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Motion.crossFade
      context.timingFunction = .strong
      animator().alphaValue = shows ? 1 : 0
    } completionHandler: {
      MainActor.assumeIsolated {
        if !self.shown {
          self.isHidden = true
        }
      }
    }
  }

  /// Hidden at once, with nothing of the last visit's transfer kept.
  func reset() {
    shown = false
    mark = nil
    isHidden = true
  }
}
