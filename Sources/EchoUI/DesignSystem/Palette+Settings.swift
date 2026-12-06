import SwiftUI

extension Palette {
  /// A group of rows on the card, a step off the card's white in light; the window's group, in dark.
  static let groupOnCard = adaptive(light: NSColor(hex: 0xF7F7F9), dark: .white.withAlphaComponent(0.05))
}
