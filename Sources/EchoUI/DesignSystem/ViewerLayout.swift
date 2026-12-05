import SwiftUI

/// The sizes of a visit's picture and what is drawn on it and in its place.
public enum ViewerLayout {
  /// A header control's capsule, as the visit's toolbar had it: 10 inside the title band above and below it.
  static let control: CGFloat = 32
  /// The inset of a header button's words inside its capsule, such as Disconnect's.
  static let capsulePadding: CGFloat = 14
  static let ring: CGFloat = 2
  /// The picture's edge while files dragged over it would go there: twice the control ring, so it reads over it.
  static let dropEdge: CGFloat = 4
  /// How strongly the picture is tinted while files dragged over it would go there.
  static let dropTint = 0.08
  /// The transfer card: the most it spreads, its symbol, and its inset from the picture's corner.
  public static let transferWidth: CGFloat = 300
  static let transferSymbol: CGFloat = 20
  static let transferPadding = EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 8)
  /// The card's distance from the picture's bottom and trailing edges.
  public static let transferBottom = Spacing.m
  /// The icon each item shows under the pointer as it is dragged out of the picture, as Finder's dragged icons are.
  public static let draggedIcon: CGFloat = 32
  /// A note's distance from the bottom while the transfer chip sits there.
  static let noteOverChip: CGFloat = 64
  static let statsWidth: CGFloat = 196
  static let statsTop: CGFloat = 36
  static let statsTrailing: CGFloat = 12
  static let messageWidth: CGFloat = 380
  /// The Mac drawn over a viewer state, and the square it sits in.
  static let messageDevice: CGFloat = 64
  /// The badge on the Mac's corner, and its symbol.
  static let messageBadge: CGFloat = 26
  static let messageBadgeIcon: CGFloat = 15
  /// The stage-coloured ring that cuts the badge out of the Mac behind it.
  static let badgeRing: CGFloat = 3
  /// Where the badge sits: 6 pt past the Mac's right edge, 4 pt up from its bottom.
  static let badgeOffset = CGSize(width: 6, height: -4)
  /// The gaps down a viewer state: the Mac to the title, the title to its line, the line to what follows it.
  static let deviceGap: CGFloat = 14
  static let bodyGap: CGFloat = 6
  static let actionsGap: CGFloat = 20
  static let actionGap = Spacing.s
  static let helpGap = Spacing.l
  static let waitingGap: CGFloat = 18
  static let codeGap = Spacing.l
  /// Around the code and its label.
  static let codeBoxPadding = EdgeInsets(top: 12, leading: 22, bottom: 14, trailing: 22)
  /// The help line's width, narrower than the message's so it reads as a footnote.
  static let helpWidth: CGFloat = 320
  /// How dark a paused picture is drawn while reconnecting.
  static let paused = 0.45
  static let icon: CGFloat = 14
  static let chipGap: CGFloat = 10
  static let pausedText = 0.85
  static let statsLabel = 0.6
  static let statsRow: CGFloat = 18
  static let statsPadding: CGFloat = 10
}
