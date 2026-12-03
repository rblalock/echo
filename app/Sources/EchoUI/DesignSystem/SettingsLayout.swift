import SwiftUI

/// Settings' and Setup's sizes.
public enum SettingsLayout {
  /// Settings' window's width.
  public static let width: CGFloat = 720
  /// Settings' window's height.
  public static let height: CGFloat = 500
  /// Setup's width.
  public static let setupWidth: CGFloat = 560
  static let sidebar: CGFloat = 200
  static let settingsTile: CGFloat = 26
  static let heroIcon: CGFloat = 72
  static let aboutIcon: CGFloat = 80
  static let aboutGap: CGFloat = 10
  static let aboutNoteGap: CGFloat = 28
  static let heroTop: CGFloat = 40
  // Lines between rows start under the text: past the padding, the tile and its gap.
  static let setupSeparator = EdgeInsets(
    top: 0,
    leading: Spacing.l + ControlLayout.tile + Spacing.m,
    bottom: 0,
    trailing: Spacing.l
  )
}
