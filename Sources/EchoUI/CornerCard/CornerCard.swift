import SwiftUI

/// The card in a corner: on the picture while files go to the other Mac or come from it, what goes and how far, with
/// Cancel, or what waits, with Bring, then for a moment how it ended; in the main window while Echo updates, what it
/// is doing, with Update or Retry. Liquid Glass, as the header's controls are, so what is behind shows through. As
/// wide as its words need in the width offered, which its host keeps to ``CornerCardLayout/width`` at most, its words
/// wrapping beyond it. Its buttons stay put as its words change; ``CornerCardCorner`` animates the change.
public struct CornerCard: View {
  let state: CornerCardState
  let primary: () -> Void
  let cancel: () -> Void

  /// Creates the card.
  ///
  /// - Parameters:
  ///   - state: What it shows.
  ///   - primary: Called when the person clicks its action.
  ///   - cancel: Called when the person cancels or dismisses it.
  public init(state: CornerCardState, primary: @escaping () -> Void, cancel: @escaping () -> Void) {
    self.state = state
    self.primary = primary
    self.cancel = cancel
  }

  /// The view's content.
  public var body: some View {
    HStack(spacing: Spacing.s) {
      // A new message replaces the words whole, fading over the last; progress within one changes in place.
      ZStack(alignment: .leading) {
        words
          .id(state.line)
          .transition(.opacity)
      }
      if let action = state.action {
        Button(action, action: primary)
          .buttonStyle(.capsule(.quietDefault, .small))
          .fixedSize(horizontal: true, vertical: false)
      }
      if let cancel = state.cancel {
        Button {
          self.cancel()
        } label: {
          Image(systemName: "xmark")
            .font(Typography.small.weight(.semibold))
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.circle(.quiet, .small))
        .help(cancel)
        .accessibilityLabel(cancel)
      }
    }
    .padding(CornerCardLayout.padding)
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.cornerCard, style: .continuous))
  }

  private var words: some View {
    HStack(spacing: Spacing.s) {
      mark
        .font(Typography.headline)
        .frame(width: CornerCardLayout.symbol, height: CornerCardLayout.symbol)
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(state.line)
          .font(Typography.callout.weight(.semibold))
          .foregroundStyle(.primary)
          .lineLimit(state.lineLimit)
        if let detail = state.detail {
          Text(detail)
            .font(Typography.small)
            .foregroundStyle(.secondary)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      if let percent = state.percent {
        // Digits change in place, as a download's do: rolled, a percent that moves several times a second was always
        // mid-roll, and 99 to 100 read as the number going blank and coming back. Laid over the widest it gets, so
        // the card keeps its width and its line doesn't wrap again as the percent gains a digit.
        ZStack(alignment: .trailing) {
          if let widest = state.widestPercent {
            Text(widest)
              .hidden()
          }
          Text(percent)
        }
        .font(Typography.small.monospacedDigit())
        .foregroundStyle(.secondary)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.updatesFrequently)
  }

  @ViewBuilder private var mark: some View {
    switch state.mark {
    case .offered:
      Image(systemName: "arrow.down.circle.fill")
        .foregroundStyle(Palette.acting)
    case .going:
      if let progress = state.progress {
        ProgressView(value: progress)
          .progressViewStyle(.circular)
          .controlSize(.mini)
      } else {
        ProgressView()
          .controlSize(.mini)
      }
    case .done:
      Image(systemName: "checkmark.circle.fill")
        .foregroundStyle(Palette.live)
    case .problem:
      Image(systemName: "exclamationmark.triangle.fill")
        .foregroundStyle(Palette.waiting)
    }
  }
}

#if DEBUG
  #Preview("Sending one file, light") {
    CornerCard(state: PreviewStates.sendingOne, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
      .preferredColorScheme(.light)
  }

  #Preview("Sending one file, dark") {
    CornerCard(state: PreviewStates.sendingOne, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
      .preferredColorScheme(.dark)
  }

  #Preview("Sending several, one more waiting") {
    CornerCard(state: PreviewStates.sendingSeveral, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
  }

  #Preview("Getting promised files") {
    CornerCard(state: PreviewStates.gettingPromised, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
  }

  #Preview("Dropped where it was let go, light") {
    CornerCard(state: PreviewStates.droppedThere, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
      .preferredColorScheme(.light)
  }

  #Preview("Dropped where it was let go, dark") {
    CornerCard(state: PreviewStates.droppedThere, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
      .preferredColorScheme(.dark)
  }

  #Preview("Saved into the folder there, links left out") {
    CornerCard(state: PreviewStates.savedThere, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
  }

  #Preview("Shown in Finder there") {
    CornerCard(state: PreviewStates.shownThere, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
  }

  #Preview("A paste still going after its ⌘V stopped waiting") {
    CornerCard(state: PreviewStates.pasteSendingLate, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
  }

  #Preview("Pasted late: press ⌘V there, light") {
    CornerCard(state: PreviewStates.copiedThere, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
      .preferredColorScheme(.light)
  }

  #Preview("Pasted late: press ⌘V there, dark") {
    CornerCard(state: PreviewStates.copiedThere, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
      .preferredColorScheme(.dark)
  }

  #Preview("Over what comes by itself: Bring, light") {
    CornerCard(state: PreviewStates.offeredToBring, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
      .preferredColorScheme(.light)
  }

  #Preview("Over what comes by itself: Bring, dark") {
    CornerCard(state: PreviewStates.offeredToBring, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
      .preferredColorScheme(.dark)
  }

  #Preview("Getting a copy from the other Mac") {
    CornerCard(state: PreviewStates.gettingCopy, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
  }

  #Preview("Copied from the other Mac") {
    CornerCard(state: PreviewStates.copiedFrom, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
  }

  #Preview("Not sent") {
    CornerCard(state: PreviewStates.transferFailed, primary: {}, cancel: {})
      .frame(maxWidth: CornerCardLayout.width)
      .padding()
      .background(.teal)
  }

  #Preview("Updating: every step, light and dark") {
    HStack(spacing: Spacing.l) {
      ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
        VStack(alignment: .trailing, spacing: Spacing.m) {
          ForEach(
            [
              PreviewStates.updateChecking, PreviewStates.updateCurrent, PreviewStates.updateAvailable,
              PreviewStates.updateDownloading, PreviewStates.updateVerifying, PreviewStates.updatePreparing,
              PreviewStates.updateWaiting, PreviewStates.updateReopening, PreviewStates.updateFailed,
            ],
            id: \.line
          ) { state in
            CornerCard(state: state, primary: {}, cancel: {})
              .frame(maxWidth: CornerCardLayout.width, alignment: .trailing)
          }
        }
        .padding()
        .background(.teal)
        .environment(\.colorScheme, scheme)
      }
    }
  }
#endif
