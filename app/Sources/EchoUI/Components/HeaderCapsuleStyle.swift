import SwiftUI

/// A button on its own glass capsule in the card's header, such as Disconnect: the whole capsule takes the click, on
/// interactive glass.
struct HeaderCapsuleStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(Typography.callout)
      .lineLimit(1)
      .padding(.horizontal, ViewerLayout.capsulePadding)
      .frame(height: ViewerLayout.control)
      .contentShape(Capsule())
      .glassEffect(.regular.interactive(), in: .capsule)
  }
}
