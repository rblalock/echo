import SwiftUI

/// The type scale: SF Pro, with monospaced digits wherever a number changes.
enum Typography {
  /// The setup window's welcome.
  static let hero = Font.system(size: 22, weight: .semibold)
  /// A viewer state's title.
  static let stateTitle = Font.system(size: 17, weight: .semibold)
  /// Headers, the prompt's title, the viewer's name.
  static let headline = Font.system(size: 13, weight: .semibold)
  /// Row text.
  static let body = Font.system(size: 13)
  /// A Mac's or a row's name.
  static let name = Font.system(size: 13, weight: .medium)
  /// Buttons and the header's controls.
  static let callout = Font.system(size: 12, weight: .medium)
  /// A callout's title in the panel.
  static let calloutTitle = Font.system(size: 12, weight: .semibold)
  /// Smaller running text: status lines, a state's explanation.
  static let small = Font.system(size: 12)
  /// Row details.
  static let caption = Font.system(size: 11)
  /// A viewer state's help line, when the fix is on the other Mac.
  static let help = Font.system(size: 11.5)
  /// The path in a help line, such as Echo Settings › Macs.
  static let helpStrong = Font.system(size: 11.5, weight: .semibold)
  /// A section label such as "Your Macs".
  static let section = Font.system(size: 11, weight: .semibold)
  /// The prompt's code's size, which its spacing follows.
  static let promptCodeSize: CGFloat = 24
  /// The approval code on the prompt.
  static let promptCode = Font.system(size: promptCodeSize, weight: .semibold)
    .monospacedDigit()
  /// The viewer's code's size, which its spacing follows.
  static let viewerCodeSize: CGFloat = 28
  /// The approval code in the viewer.
  static let viewerCode = Font.system(size: viewerCodeSize, weight: .semibold)
    .monospacedDigit()
  /// The stats card.
  static let stats = Font.system(size: 11, weight: .medium)
    .monospacedDigit()
  /// The key caps in notes.
  static let keyCap = Font.system(size: 11)

  /// Extra space between the lines of running text, so it sets as loosely as drawn: caption 11/15, body 13/18.
  static let captionLeading: CGFloat = 2
  static let bodyLeading: CGFloat = 2

  /// The spacing of a code's digits, a share of its size.
  static let codeSpacing: CGFloat = 0.28
  /// The gap between a name and the line under it.
  static let lineGap: CGFloat = 1
  /// The app's name in About.
  static let aboutTitle = Font.system(size: 20, weight: .semibold)
}
