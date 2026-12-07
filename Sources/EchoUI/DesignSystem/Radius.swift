import SwiftUI

/// Corner radii.
enum Radius {
  static let panel: CGFloat = 16
  // The prompt's and the banner's corners follow what sits in them: a 14 pt button 16 pt in, an 8 pt icon 12 pt in.
  static let banner: CGFloat = 20
  static let prompt: CGFloat = 30
  static let group: CGFloat = 12
  static let row: CGFloat = 10
  // The panel's radius less its inset, so the rows' corners follow the panel's.
  static let menuRow = panel - PanelLayout.inset
  static let tile: CGFloat = 7
  /// A name's field, in place in its row or in the editor.
  static let field: CGFloat = 5
  static let stats: CGFloat = 10
  /// The corner card: a capsule at one line, its corners following the close button 8 pt in at two.
  static let cornerCard: CGFloat = 20
}
