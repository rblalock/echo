import SwiftUI

/// A solid dark capsule over the picture: the control note, Reconnecting, the watching-only note.
struct OverlayChip<Content: View>: View {
  var height = ControlLayout.chip
  @ViewBuilder let content: Content

  var body: some View {
    HStack(spacing: Spacing.s) {
      content
    }
    .font(Typography.callout)
    .foregroundStyle(Palette.overlayText)
    .padding(.horizontal, ControlLayout.chipPadding)
    .frame(height: height)
    .background(Palette.overlay, in: Capsule())
  }
}
