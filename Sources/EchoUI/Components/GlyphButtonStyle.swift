import SwiftUI

/// A symbol alone in a circle, lit under the pointer: the sidebar toggle, with a fine ring, and the gear, without.
struct GlyphButtonStyle: ButtonStyle {
  /// Whether it stands on the dark card, where its ink, ring and light turn pale.
  var onStage = false
  /// Whether it draws its fine ring.
  var ringed = false

  func makeBody(configuration: Configuration) -> some View {
    GlyphButtonBody(configuration: configuration, onStage: onStage, ringed: ringed)
  }
}

#if DEBUG
  #Preview("Plain, ringed, and on the dark card") {
    HStack(spacing: Spacing.l) {
      Button {
      } label: {
        Image(systemName: "gearshape")
      }
      .buttonStyle(GlyphButtonStyle())
      Button {
      } label: {
        Image(systemName: "sidebar.left")
      }
      .buttonStyle(GlyphButtonStyle(ringed: true))
      Button {
      } label: {
        Image(systemName: "sidebar.left")
      }
      .buttonStyle(GlyphButtonStyle(onStage: true, ringed: true))
      .padding(Spacing.s)
      .background(Palette.cardOnStage)
    }
    .padding(Spacing.l)
    .background(Palette.groundRecessed)
  }
#endif
