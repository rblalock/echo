import SwiftUI

extension Palette {
  /// The window's own ground, which the sidebar stands on.
  static let groundRecessed = adaptive(light: NSColor(hex: 0xF2F2F4), dark: NSColor(hex: 0x18181A))
  /// The card.
  static let card = adaptive(light: .white, dark: NSColor(hex: 0x1F1F22))
  /// The card's edge.
  static let cardStroke = adaptive(light: .black.withAlphaComponent(0.08), dark: .white.withAlphaComponent(0.07))
  /// The card while another Mac's picture is on it, in either appearance.
  static let cardOnStage = Color(nsColor: NSColor(hex: 0x18191D))
  /// The card's edge while a picture is on it.
  static let cardStrokeOnStage = Color.white.opacity(0.07)
  /// The header's words on the dark card, as words on the picture.
  static let inkOnStage = overlayText
  /// The header's state on the dark card.
  static let inkSecondaryOnStage = inkOnStage.opacity(0.55)
  /// A sidebar row's selection.
  static let selection = adaptive(light: .white, dark: .white.withAlphaComponent(0.12))
  /// The selection's fine rim.
  static let selectionStroke = adaptive(light: .black.withAlphaComponent(0.06), dark: .white.withAlphaComponent(0.06))
  /// The selection's shadow, in light only.
  static let selectionShadow = adaptive(light: .black.withAlphaComponent(0.1), dark: .clear)
  /// A sidebar row under the pointer.
  static let rowHover = adaptive(light: .black.withAlphaComponent(0.035), dark: .white.withAlphaComponent(0.035))
  /// A sidebar row or a round button while pressed.
  static let controlPressed = adaptive(light: .black.withAlphaComponent(0.11), dark: .white.withAlphaComponent(0.16))
  /// A round glyph button under the pointer.
  static let glyphHover = adaptive(light: .black.withAlphaComponent(0.05), dark: .white.withAlphaComponent(0.08))
  /// A round button while pressed, on the dark card.
  static let controlPressedOnStage = Color.white.opacity(0.16)
  /// A round glyph button under the pointer, on the dark card.
  static let glyphHoverOnStage = Color.white.opacity(0.1)
  /// The sidebar toggle's ring.
  static let toggleStroke = adaptive(light: .black.withAlphaComponent(0.1), dark: .white.withAlphaComponent(0.12))
  /// The sidebar toggle's ring on the dark card.
  static let toggleStrokeOnStage = Color.white.opacity(0.16)
  /// A glyph's ink: the toggle's and the gear's.
  static let glyph = adaptive(light: NSColor(hex: 0x5A5A5F), dark: NSColor(hex: 0xAEAEB2))
  /// The toggle's ink on the dark card.
  static let glyphOnStage = Color.white.opacity(0.82)
  /// The shadow of the sidebar shown over the card.
  static let raisedShadow = adaptive(light: .black.withAlphaComponent(0.16), dark: .black.withAlphaComponent(0.5))
  /// Over the card's stage while the switch prompt asks.
  static let scrim = Color.black.opacity(0.3)
  /// A device drawn large on a Mac's page.
  static let device = Color(nsColor: NSColor(hex: 0x8E8E93))
  /// The dashed ring round "Add a Mac…"'s plus.
  static let addRing = Color(nsColor: .tertiaryLabelColor)
}
