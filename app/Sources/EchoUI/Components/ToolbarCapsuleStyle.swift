import SwiftUI

/// A toolbar button on its own capsule, such as Disconnect: the whole capsule takes the click, on interactive glass.
struct ToolbarCapsuleStyle: ButtonStyle {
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

extension ButtonStyle where Self == ToolbarCapsuleStyle {
  /// A toolbar button on its own capsule.
  static var toolbarCapsule: ToolbarCapsuleStyle {
    ToolbarCapsuleStyle()
  }
}
