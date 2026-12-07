import SwiftUI

/// A corner card in the bottom-trailing corner of the room its host gives it, which is the card's own size: it fades
/// in and out, and as what it shows changes, its words cross-fade while its glass takes the new shape from the
/// corner, all in one animation. With Reduce Motion on, each change shows at once.
public struct CornerCardCorner: View {
  let state: CornerCardState?
  let primary: () -> Void
  let cancel: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Creates the corner.
  ///
  /// - Parameters:
  ///   - state: What the card shows, or nil for no card.
  ///   - primary: Called when the person clicks its action.
  ///   - cancel: Called when the person cancels or dismisses it.
  public init(state: CornerCardState?, primary: @escaping () -> Void, cancel: @escaping () -> Void) {
    self.state = state
    self.primary = primary
    self.cancel = cancel
  }

  /// The view's content.
  public var body: some View {
    ZStack(alignment: .bottomTrailing) {
      if let state {
        CornerCard(state: state, primary: primary, cancel: cancel)
          .transition(.opacity)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    .animation(reduceMotion ? nil : Motion.strong(Motion.cardReshape), value: state)
  }
}

#if DEBUG
  #Preview("In its corner, light and dark") {
    HStack(spacing: Spacing.l) {
      ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
        CornerCardCorner(state: PreviewStates.updateAvailable, primary: {}, cancel: {})
          .frame(width: CornerCardLayout.width, height: CornerCardLayout.width / 2)
          .background(.teal)
          .environment(\.colorScheme, scheme)
      }
    }
  }
#endif
