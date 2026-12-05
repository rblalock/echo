import AppKit
import EchoUI
import SwiftUI

/// The transfer card in the picture's corner, taking clicks, for its Cancel: it fades in and out as a message does,
/// follows the transfer while it shows, and how the transfer ended cross-fades in over how far it had got.
final class TransferChipView: NSHostingView<TransferChip> {
  private var shown = false
  // How the transfer shown stood when last drawn, so its ending cross-fades in.
  private var mark: TransferState.Mark?

  /// Creates the card, hidden.
  convenience init() {
    self.init(rootView: TransferChip(state: TransferState(line: "", mark: .going)) { _ in })
  }

  required init(rootView: TransferChip) {
    super.init(rootView: rootView)
    safeAreaRegions = []
    sizingOptions = []
    isHidden = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    nil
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
      rootView = TransferChip(state: transfer, send: send)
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
