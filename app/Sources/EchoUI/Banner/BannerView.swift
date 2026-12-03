import SwiftUI

/// The banner on the shared Mac while another Mac is connected, with Stop.
public struct BannerView: View {
  let state: BannerState
  let stop: () -> Void

  /// Creates the banner.
  public init(state: BannerState, stop: @escaping () -> Void) {
    self.state = state
    self.stop = stop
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
      Spacer(minLength: 0)
      Button(state.stop, action: stop)
        .buttonStyle(.capsule)
    }
    .padding(Spacing.m)
    .frame(width: ApprovalLayout.bannerWidth)
    .glassCard(radius: Radius.banner)
  }
}

#if DEBUG
  #Preview("A Mac connected, dark") {
    BannerView(state: PreviewStates.banner) {}
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("A Mac connected") {
    BannerView(state: PreviewStates.banner) {}
      .padding()
  }
#endif
