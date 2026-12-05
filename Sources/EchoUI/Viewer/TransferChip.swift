import SwiftUI

/// The card in the picture's bottom-right corner while files go to the other Mac or come from it: what goes and how
/// far, with Cancel, or what waits, with Bring; then for a moment how it ended. Liquid Glass, as the header's controls
/// are, so the picture shows through it. As wide as its words need in the width offered, which its host keeps to
/// ``ViewerLayout/transferWidth`` at most, its words wrapping beyond it. Its percent's digits change in place; the view
/// hosting it cross-fades the ending in, as it sizes the card to its words at once.
public struct TransferChip: View {
  let state: TransferState
  let send: (ViewerEvent) -> Void

  /// Creates the card.
  ///
  /// - Parameters:
  ///   - state: What it shows.
  ///   - send: Called when the person cancels, or asks for what waits.
  public init(state: TransferState, send: @escaping (ViewerEvent) -> Void) {
    self.state = state
    self.send = send
  }

  /// The view's content.
  public var body: some View {
    HStack(spacing: Spacing.s) {
      HStack(spacing: Spacing.s) {
        mark
          .font(Typography.headline)
          .frame(width: ViewerLayout.transferSymbol, height: ViewerLayout.transferSymbol)
        VStack(alignment: .leading, spacing: Spacing.xxs) {
          Text(state.line)
            .font(Typography.callout.weight(.semibold))
            .foregroundStyle(lineColour)
            .lineLimit(2)
          if let detail = state.detail {
            Text(detail)
              .font(Typography.small)
              .foregroundStyle(.secondary)
              .lineLimit(2)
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
      if let action = state.action {
        Button(action) {
          send(.bringFiles)
        }
        .buttonStyle(.capsule(.quietDefault, .small))
      }
      if let cancel = state.cancel {
        Button {
          send(.cancelTransfer)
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
    .padding(ViewerLayout.transferPadding)
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
    .onChange(of: state.announcement) { _, said in
      if let said {
        AccessibilityNotification.Announcement(said)
          .post()
      }
    }
  }

  // The first line takes the accent while files go, as a link's title does; how it ended reads in the symbol.
  private var lineColour: Color {
    state.mark == .going ? Palette.acting : .primary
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
    TransferChip(state: PreviewStates.sendingOne) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
      .preferredColorScheme(.light)
  }

  #Preview("Sending one file, dark") {
    TransferChip(state: PreviewStates.sendingOne) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
      .preferredColorScheme(.dark)
  }

  #Preview("Sending several, one more waiting") {
    TransferChip(state: PreviewStates.sendingSeveral) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
  }

  #Preview("Getting promised files") {
    TransferChip(state: PreviewStates.gettingPromised) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
  }

  #Preview("Dropped where it was let go, light") {
    TransferChip(state: PreviewStates.droppedThere) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
      .preferredColorScheme(.light)
  }

  #Preview("Dropped where it was let go, dark") {
    TransferChip(state: PreviewStates.droppedThere) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
      .preferredColorScheme(.dark)
  }

  #Preview("Saved into the folder there, links left out") {
    TransferChip(state: PreviewStates.savedThere) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
  }

  #Preview("Shown in Finder there") {
    TransferChip(state: PreviewStates.shownThere) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
  }

  #Preview("A paste still going after its ⌘V stopped waiting") {
    TransferChip(state: PreviewStates.pasteSendingLate) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
  }

  #Preview("Pasted late: press ⌘V there, light") {
    TransferChip(state: PreviewStates.copiedThere) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
      .preferredColorScheme(.light)
  }

  #Preview("Pasted late: press ⌘V there, dark") {
    TransferChip(state: PreviewStates.copiedThere) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
      .preferredColorScheme(.dark)
  }

  #Preview("Over what comes by itself: Bring, light") {
    TransferChip(state: PreviewStates.offeredToBring) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
      .preferredColorScheme(.light)
  }

  #Preview("Over what comes by itself: Bring, dark") {
    TransferChip(state: PreviewStates.offeredToBring) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
      .preferredColorScheme(.dark)
  }

  #Preview("Getting a copy from the other Mac") {
    TransferChip(state: PreviewStates.gettingCopy) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
  }

  #Preview("Copied from the other Mac") {
    TransferChip(state: PreviewStates.copiedFrom) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
  }

  #Preview("Not sent") {
    TransferChip(state: PreviewStates.transferFailed) { _ in }
      .frame(maxWidth: ViewerLayout.transferWidth)
      .padding()
      .background(.teal)
  }
#endif
