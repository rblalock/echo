import SwiftUI

/// The note on the shared Mac when the other Mac clicks one of Echo's own windows: a card like the banner, with nothing
/// to press.
public struct GuardNoteView: View {
  let state: GuardNoteState

  /// Creates the note.
  public init(state: GuardNoteState) {
    self.state = state
  }

  /// The view's content.
  public var body: some View {
    HStack(spacing: ApprovalLayout.iconGap) {
      AppIconArt(side: ApprovalLayout.bannerIcon)
      VStack(alignment: .leading, spacing: Typography.lineGap) {
        Text(state.title)
          .font(Typography.headline)
        Text(state.detail)
          .font(Typography.small)
          .foregroundStyle(.secondary)
      }
      .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
    }
    .padding(Spacing.m)
    .frame(width: ApprovalLayout.bannerWidth)
    .glassCard(radius: Radius.banner)
    .accessibilityElement(children: .combine)
  }
}

#if DEBUG
  #Preview("Echo's window clicked from another Mac, dark") {
    GuardNoteView(state: PreviewStates.guardNote)
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("Echo's window clicked from another Mac") {
    GuardNoteView(state: PreviewStates.guardNote)
      .padding()
  }
#endif
