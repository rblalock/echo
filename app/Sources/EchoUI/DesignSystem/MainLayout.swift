import SwiftUI

/// The main window's sizes.
public enum MainLayout {
  /// The sidebar: its rows 216 across inside its 10-point sides.
  static let sidebarWidth: CGFloat = 236
  /// The sidebar's inset at its sides, which its rows' capsules keep to.
  static let sidebarInset: CGFloat = 10
  /// A row: its 28-point tile and 8 above and below it.
  static let rowHeight = ControlLayout.macRow
  static let rowGap = Spacing.xxs
  /// A row's content inset inside its capsule.
  static let rowInset = ControlLayout.macRowInset
  /// Between a row's tile and its words.
  static let iconGap = ControlLayout.macRowGap
  /// A section's heading: in line with the rows' tiles, 6 above the rows under it.
  static let headingInset = EdgeInsets(top: Spacing.xs, leading: rowInset, bottom: 6, trailing: rowInset)
  /// Above a section's heading after another section.
  static let sectionGap: CGFloat = 14
  /// Round the gear at the sidebar's foot.
  static let footInset = EdgeInsets(top: 10, leading: 14, bottom: Spacing.m, trailing: 14)
  /// The plus in "Add a Mac…"'s dashed ring, and the ring's line.
  static let addPlus: CGFloat = 12
  static let addRing: CGFloat = 1.2
  static let addDash: [CGFloat] = [3, 2]
  /// The sidebar toggle and the gear: a symbol alone in a circle.
  static let toggleSide: CGFloat = 28
  static let glyph: CGFloat = 15
  /// From the window buttons to the sidebar toggle beside them.
  public static let lightsGap: CGFloat = 10
  /// Between the sidebar toggle and the header's words while the sidebar is hidden.
  static let toggleClearance = Spacing.s
  /// The header's inset at its sides, and between its parts.
  static let headerInset: CGFloat = 14
  static let headerGap: CGFloat = 10
  /// The room round a header control in the title band: from the window's top edge to it, from it to the card under
  /// the band, and from the last one to the window's trailing edge.
  static let headerRoom = WindowChrome.centreLine - ViewerLayout.control / 2
  /// The header's trailing inset over the card, so its last control stands ``headerRoom`` from the window's edge.
  static let headerTrailing = headerRoom - WindowChrome.cardInset
  /// Between the header's groups of controls: a unified toolbar's gap between its items, measured.
  static let controlGap = Spacing.s
  /// The picture's inset inside the card, at every side.
  static let stageInset: CGFloat = 10
  /// The picture's corner on the stage; square in full screen.
  public static let screenRadius: CGFloat = 6
  /// A page's widest line, and how far above the middle it stands.
  static let pageWidth: CGFloat = 420
  static let pageLift: CGFloat = 80
  static let pageGap = Spacing.m
  /// A Mac drawn on its page, and the badge on its corner.
  static let pageDevice = CGSize(width: 150, height: 112)
  static let pageBadge: CGFloat = 28
  static let pageBadgeIcon: CGFloat = 14
  static let pageBadgeRing: CGFloat = 4
  /// Where the page's badge sits: 2 in from the Mac's right edge, 6 up from its bottom.
  static let pageBadgeOffset = CGSize(width: -2, height: -6)
  /// How faded an offline Mac's page is drawn.
  static let dimmed = 0.5
  /// The empty page's mark.
  static let pageMark: CGFloat = 64
  /// Above the page's name, and above its button.
  static let pageTitleGap = Spacing.s
  static let openGap: CGFloat = 10
  /// The button that opens a Mac.
  static let openHeight: CGFloat = 38
  static let openMinWidth: CGFloat = 180
  /// The connecting mark's rings, the mark in them, and their line.
  static let rings: CGFloat = 84
  static let ringMark: CGFloat = 52
  static let ringWidth: CGFloat = 2
  static let ringCount = 3
  /// A ring's scale and opacity as it leaves the mark, and its scale as it goes.
  static let ringFrom = 0.6
  static let ringTo = 1.9
  static let ringOpacity = 0.55
  /// Between the rings, the words and Cancel while connecting.
  static let connectingGap = Spacing.xl
  /// The switch prompt: its width, its inset, how far down the stage it stands, its corner and its gaps.
  static let promptWidth: CGFloat = 320
  static let promptPadding = Spacing.xl
  static let promptTop: CGFloat = 70
  static let promptRadius: CGFloat = 22
  static let promptGap = Spacing.m
  static let promptButtonGap = Spacing.s
  /// The control hint: its height, its inset, and how far up from the stage's bottom it stands.
  static let hintHeight: CGFloat = 32
  static let hintPadding: CGFloat = 14
  static let hintBottom: CGFloat = 22
  /// How far the hint, and a page, rise as they come in.
  static let hintRise: CGFloat = 8
  static let stageRise: CGFloat = 6
  /// The window's first size, as much of a small screen as it can take.
  public static let firstSize = CGSize(width: 1120, height: 728)
  /// The least the window can be made: room for the header's narrowest controls, and tall enough for a Mac's page.
  public static let leastSize = CGSize(width: 480, height: 360)
  /// How far past a threshold the window must go to cross back.
  static let fitRoom = Spacing.m
}
