import SwiftUI

extension Typography {
  /// A Settings section's title, at the top of the card.
  static let settingsTitle = Font.system(size: 22, weight: .bold)
  /// The line under it.
  static let settingsLead = Font.system(size: 12.5)
  /// This Mac's name on its panel.
  static let thisMacPanelName = Font.system(size: 16, weight: .semibold)
  /// A row's detail on a card.
  static let cardDetail = Font.system(size: 11.5)
  /// The version at the sidebar's foot.
  static let sidebarVersion = Font.system(size: 10.5)
  /// A large key cap's symbol, such as ⌘, and its word, such as Esc, smaller as a word is wider.
  static let keySymbol = Font.system(size: 16, weight: .semibold)
  static let keyWord = Font.system(size: 13, weight: .semibold)
  /// The extra leading of the lines under a title in Settings: 12.5/18 and 11.5/16.
  static let settingsLeading: CGFloat = 3
}
