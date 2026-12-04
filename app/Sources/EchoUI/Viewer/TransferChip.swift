import SwiftUI

/// The card in the picture's bottom-right corner while files go to the other Mac: what goes and how far, with Cancel,
/// then for a moment how it ended. Liquid Glass, as the toolbar is, so the picture shows through it. Its percent rolls
/// as it climbs; the window around it cross-fades the ending in, as it sizes the card to its words at once.
public struct TransferChip: View {
  let state: TransferState
  let send: (ViewerEvent) -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Creates the card.
  ///
  /// - Parameters:
  ///   - state: What it shows.
  ///   - send: Called when the person cancels.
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
        .frame(maxWidth: .infinity, alignment: .leading)
        if let percent = state.percent {
          Text(percent)
            .font(Typography.small.monospacedDigit())
            .foregroundStyle(.secondary)
            .contentTransition(numberChange)
            .animation(Motion.numberChange, value: percent)
        }
      }
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.updatesFrequently)
      if let cancel = state.cancel {
        Button {
          send(.cancelTransfer)
        } label: {
          Image(systemName: "xmark")
            .font(Typography.small.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(width: ViewerLayout.transferClose, height: ViewerLayout.transferClose)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .help(cancel)
        .accessibilityLabel(cancel)
      }
    }
    .padding(ViewerLayout.transferPadding)
    .frame(maxWidth: ViewerLayout.transferWidth)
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

  // The percent's digits roll up as it goes; with Reduce Motion they cross-fade.
  private var numberChange: ContentTransition {
    reduceMotion ? .opacity : .numericText(countsDown: false)
  }
}

#if DEBUG
  #Preview("Sending one file, light") {
    TransferChip(state: PreviewStates.sendingOne) { _ in }
      .padding()
      .background(.teal)
      .preferredColorScheme(.light)
  }

  #Preview("Sending one file, dark") {
    TransferChip(state: PreviewStates.sendingOne) { _ in }
      .padding()
      .background(.teal)
      .preferredColorScheme(.dark)
  }

  #Preview("Sending several, one more waiting") {
    TransferChip(state: PreviewStates.sendingSeveral) { _ in }
      .padding()
      .background(.teal)
  }

  #Preview("Getting promised files") {
    TransferChip(state: PreviewStates.gettingPromised) { _ in }
      .padding()
      .background(.teal)
  }

  #Preview("Dropped where it was let go, light") {
    TransferChip(state: PreviewStates.droppedThere) { _ in }
      .padding()
      .background(.teal)
      .preferredColorScheme(.light)
  }

  #Preview("Dropped where it was let go, dark") {
    TransferChip(state: PreviewStates.droppedThere) { _ in }
      .padding()
      .background(.teal)
      .preferredColorScheme(.dark)
  }

  #Preview("Saved into the folder there, links left out") {
    TransferChip(state: PreviewStates.savedThere) { _ in }
      .padding()
      .background(.teal)
  }

  #Preview("Shown in Finder there") {
    TransferChip(state: PreviewStates.shownThere) { _ in }
      .padding()
      .background(.teal)
  }

  #Preview("A paste still going after its ⌘V stopped waiting") {
    TransferChip(state: PreviewStates.pasteSendingLate) { _ in }
      .padding()
      .background(.teal)
  }

  #Preview("Pasted late: press ⌘V there, light") {
    TransferChip(state: PreviewStates.copiedThere) { _ in }
      .padding()
      .background(.teal)
      .preferredColorScheme(.light)
  }

  #Preview("Pasted late: press ⌘V there, dark") {
    TransferChip(state: PreviewStates.copiedThere) { _ in }
      .padding()
      .background(.teal)
      .preferredColorScheme(.dark)
  }

  #Preview("Not sent") {
    TransferChip(state: PreviewStates.transferFailed) { _ in }
      .padding()
      .background(.teal)
  }
#endif
