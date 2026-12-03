import SwiftUI

/// "✓ On": a permission or a way of finding Macs that works.
struct OnStatus: View {
  let text: String

  var body: some View {
    HStack(spacing: Spacing.xs) {
      Image(systemName: "checkmark")
        .font(.system(size: ControlLayout.onIcon, weight: .semibold))
        .foregroundStyle(Palette.live)
      Text(text)
        .font(Typography.callout)
        .foregroundStyle(.secondary)
    }
  }
}

#if DEBUG
  #Preview("On") {
    OnStatus(text: "On")
      .padding()
  }
#endif
