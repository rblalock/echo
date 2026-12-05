import SwiftUI

/// The stats overlay: one line per measure, labels on the left, values on the right.
public struct StatsView: View {
  private let state: StatsState

  /// Creates the overlay.
  ///
  /// - Parameter state: What to show.
  public init(state: StatsState) {
    self.state = state
  }

  /// The overlay's content.
  public var body: some View {
    VStack(spacing: 0) {
      ForEach(state.lines) { line in
        HStack {
          Text(line.label)
            .foregroundStyle(Palette.overlayText.opacity(ViewerLayout.statsLabel))
          Spacer()
          Text(line.value)
            .foregroundStyle(Palette.overlayText)
        }
        .frame(height: ViewerLayout.statsRow)
      }
    }
    .font(Typography.stats)
    .padding(.horizontal, Spacing.m)
    .padding(.vertical, ViewerLayout.statsPadding)
    .frame(width: ViewerLayout.statsWidth)
    .background(Palette.overlay, in: .rect(cornerRadius: Radius.stats))
  }
}

#if DEBUG
  #Preview("Stats over a picture") {
    StatsView(state: StatsState(lines: PreviewStates.controlling.statsLines))
      .padding()
      .background(.teal)
  }
#endif
