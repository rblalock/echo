import SwiftUI

extension View {
  /// Sets the view on a panel of its own in Settings' column, as This Mac's name and the control shortcut stand: the
  /// groups' ground, a larger corner and a hairline edge.
  ///
  /// - Returns: The view on its panel.
  func panelGround() -> some View {
    background(Palette.groupOnCard, in: RoundedRectangle(cornerRadius: SettingsLayout.panelRadius, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: SettingsLayout.panelRadius, style: .continuous)
          .strokeBorder(Palette.groupStroke, lineWidth: ControlLayout.hairline)
      }
  }
}
