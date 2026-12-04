import SwiftUI

/// The prompt's and the banner's sizes.
public enum ApprovalLayout {
  /// The prompt's width.
  public static let width: CGFloat = 320
  /// The prompt's gap below the top of the screen.
  public static let top: CGFloat = 56
  /// The banner's width.
  public static let bannerWidth: CGFloat = 356
  /// The banner's gap from the top and right of the screen.
  public static let bannerInset: CGFloat = 12
  static let icon: CGFloat = 56
  static let bannerIcon: CGFloat = 36
  static let iconGap: CGFloat = 10
  static let messageGap: CGFloat = 6
  static let codeGap: CGFloat = 14
  /// Around the banner's row for what this Mac can't give.
  static let fixPadding = EdgeInsets(top: Spacing.s, leading: iconGap, bottom: Spacing.s, trailing: iconGap)
}
