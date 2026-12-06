import SwiftUI

/// The colours macOS has no name for, each in light and dark. Everything else is a system colour: labels,
/// separators, the accent, green and orange.
enum Palette {
  /// Tiles and hovered rows.
  static let fill = adaptive(light: .black.withAlphaComponent(0.065), dark: .white.withAlphaComponent(0.09))
  /// A row or button while pressed.
  static let fillPressed = adaptive(light: .black.withAlphaComponent(0.1), dark: .white.withAlphaComponent(0.13))
  /// A plain button's outline, and a name's field's, strong enough to show on a white group.
  static let controlStroke = adaptive(
    light: .black.withAlphaComponent(0.11),
    dark: .white.withAlphaComponent(0.08)
  )
  /// Behind the prompt's code.
  static let fillSoft = adaptive(light: .black.withAlphaComponent(0.04), dark: .white.withAlphaComponent(0.06))
  /// A group of rows.
  static let group = adaptive(light: .white, dark: .white.withAlphaComponent(0.05))
  /// A group's edge.
  static let groupStroke = adaptive(
    light: .black.withAlphaComponent(0.065),
    dark: .white.withAlphaComponent(0.06)
  )
  /// A selected segment, and a name's field.
  static let segment = adaptive(light: .white, dark: .white.withAlphaComponent(0.17))
  /// The person using this Mac, in the panel; and the one thing to do on glass.
  static let accentSoft = adaptive(
    light: NSColor.controlAccentColor.withAlphaComponent(0.10),
    dark: NSColor.controlAccentColor.withAlphaComponent(0.18)
  )
  /// The one thing to do on glass while pressed, a step past ``accentSoft``.
  static let accentHeld = adaptive(
    light: NSColor.controlAccentColor.withAlphaComponent(0.18),
    dark: NSColor.controlAccentColor.withAlphaComponent(0.28)
  )
  /// The stats and notes drawn on the picture: solid, never blurred.
  static let overlay = Color(nsColor: ink.withAlphaComponent(0.82))
  /// Text on an overlay.
  static let overlayText = Color(nsColor: NSColor(hex: 0xF5F5F7))

  /// A status that is live: sharing, watching.
  static let live = Color.green
  /// A status of the person's own doing: controlling.
  static let acting = Color.accentColor
  /// A status that waits: connecting, reconnecting, not answering. Also a viewer state's badge when it waits on
  /// someone or asks for care.
  static let waiting = Color.orange
  /// A viewer state's badge when it ended and nothing is pending. White on it is 3.3:1 in light, 5.2:1 in dark.
  static let badge = adaptive(light: NSColor(hex: 0x8E8E93), dark: NSColor(hex: 0x6C6C70))
  /// Symbols on the waiting orange: dark, as white on it is 2.3:1 and this is 7.8:1 in light, 8.1:1 in dark.
  static let onWaiting = Color(nsColor: ink)
  /// A status at rest.
  static let resting = Color(nsColor: .tertiaryLabelColor)
  /// A window's own background, as Setup's.
  static let window = Color(nsColor: .windowBackgroundColor)
  /// The dimming over a paused picture.
  static let pausedDim = Color.black.opacity(ViewerLayout.paused)
  /// The picture's tint while files dragged over it would go there.
  static let dropTint = Color.accentColor.opacity(ViewerLayout.dropTint)
  /// The words under a paused picture's chip.
  static let pausedText = Color.white.opacity(ViewerLayout.pausedText)
  /// Words and symbols on the accent colour.
  static let onAccent = Color.white
  /// A control's small drop shadow, its strength set where it is used.
  static let shadow = Color.black
  private static let ink = NSColor(hex: 0x161618)

  static func adaptive(light: NSColor, dark: NSColor) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
      }
    )
  }
}
