import SwiftUI

/// Echo's icon on a quiet well the card's width, so it reads as the one thing to pick up, with what to do with it
/// under the well. The app hands in the icon, which it makes draggable.
struct DragWell<Icon: View>: View {
  let icon: Icon
  let caption: String

  var body: some View {
    VStack(spacing: Spacing.s) {
      icon
        .frame(width: GuideLayout.icon, height: GuideLayout.icon)
        .frame(maxWidth: .infinity, minHeight: GuideLayout.well, maxHeight: GuideLayout.well)
        .background(
          RoundedRectangle(cornerRadius: Radius.group, style: .continuous)
            .fill(Palette.fillSoft)
        )
        .overlay(
          RoundedRectangle(cornerRadius: Radius.group, style: .continuous)
            .strokeBorder(Palette.groupStroke, lineWidth: ControlLayout.hairline)
        )
      Text(caption)
        .font(Typography.caption)
        .foregroundStyle(.secondary)
    }
  }
}

#if DEBUG
  #Preview("Drag well") {
    DragWell(icon: AppIconArt(side: GuideLayout.icon), caption: PreviewStates.guideAccessibility.wellCaption ?? "")
      .padding()
      .frame(width: GuideLayout.width)
  }

  #Preview("Drag well, dark") {
    DragWell(icon: AppIconArt(side: GuideLayout.icon), caption: PreviewStates.guideAccessibility.wellCaption ?? "")
      .padding()
      .frame(width: GuideLayout.width)
      .background(Palette.window)
      .preferredColorScheme(.dark)
  }
#endif
