import SwiftUI

/// How a group of rows is drawn: on a window's ground with square tiles, as Setup's, or on a card with round tiles and
/// quiet buttons, as Settings', in the main window's style.
enum FormLook {
  /// On the window's ground.
  case window
  /// On the card.
  case card

  /// Between a row's tile, its words and its control.
  static let rowGap = Spacing.m

  /// The group's ground.
  var ground: Color {
    switch self {
    case .window: Palette.group
    case .card: Palette.groupOnCard
    }
  }

  /// The shape of the tile before a row's name.
  var tileShape: Tile.Shape {
    switch self {
    case .window: .square
    case .card: .circle
    }
  }

  /// The tile's side.
  var tile: CGFloat {
    switch self {
    case .window: ControlLayout.tile
    case .card: 30
    }
  }

  /// A row's inset.
  var rowInset: EdgeInsets {
    switch self {
    case .window: EdgeInsets(top: Spacing.m, leading: Spacing.l, bottom: Spacing.m, trailing: Spacing.l)
    case .card: EdgeInsets(top: 11, leading: Spacing.m, bottom: 11, trailing: 14)
    }
  }

  /// A row's least height.
  var rowHeight: CGFloat {
    switch self {
    case .window: ControlLayout.rowHeight
    case .card: 52
    }
  }

  /// A row's detail.
  var detail: Font {
    switch self {
    case .window: Typography.caption
    case .card: Typography.cardDetail
    }
  }

  /// Between a row's name and its detail.
  var detailGap: CGFloat {
    switch self {
    case .window: Typography.lineGap
    case .card: Spacing.xxs
    }
  }

  /// The group's title: a heading over a window's group, a quiet label over a card's.
  var title: Font {
    switch self {
    case .window: Typography.headline
    case .card: Typography.section
    }
  }

  /// The title's ink.
  var titleStyle: HierarchicalShapeStyle {
    switch self {
    case .window: .primary
    case .card: .secondary
    }
  }

  /// Where the lines between rows start and end: under the words, past the tile.
  var separator: EdgeInsets {
    EdgeInsets(top: 0, leading: rowInset.leading + tile + Self.rowGap, bottom: 0, trailing: rowInset.trailing)
  }

  /// A row's button: the control face on the window, a quiet wash on the card.
  var button: CapsuleButtonStyle.Kind {
    switch self {
    case .window: .plain
    case .card: .quiet
    }
  }

  /// A permission's Allow…: plain on the window; on the card the one button in the accent's wash, as the one thing
  /// that needs the person.
  var allow: CapsuleButtonStyle.Kind {
    switch self {
    case .window: .plain
    case .card: .quietDefault
    }
  }

  /// A permission's Reopen: filled on the window, as Setup's one thing to do once asked; quiet on the card.
  var reopen: CapsuleButtonStyle.Kind {
    switch self {
    case .window: .primary
    case .card: .quiet
    }
  }
}
