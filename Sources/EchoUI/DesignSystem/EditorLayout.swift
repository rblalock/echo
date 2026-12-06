import SwiftUI

/// The editor of a Mac's name and icon: a popover wide enough for every icon in one row.
enum EditorLayout {
  static let padding = Spacing.l
  /// Between the figure, the name, the icons and the buttons.
  static let gap = Spacing.m
  /// The Mac drawn at the top, as large as in a viewer message.
  static let figure = ViewerLayout.messageDevice
  /// Between the name's field and the note under it.
  static let noteGap = Spacing.xs
  /// An icon's tile, and the symbol in it.
  static let choice: CGFloat = 36
  static let choiceIcon: CGFloat = 17
  static let choiceGap = Spacing.xs
  /// Every icon and the gaps between them in one row, with the popover's padding on both sides.
  static let width = choice * icons + choiceGap * (icons - 1) + padding * 2
  private static let icons = CGFloat(MacIcon.allCases.count)
  /// How far a name changed in place has its field beyond its words, across and up and down: drawn out from the words,
  /// so they stay where the name was.
  static let renameInset = EdgeInsets(top: Spacing.xxs, leading: Spacing.xs, bottom: Spacing.xxs, trailing: Spacing.xs)
  /// Above the buttons, so they stand apart from the icons.
  static let buttonsGap = Spacing.xs
}
