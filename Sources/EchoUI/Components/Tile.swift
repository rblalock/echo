import SwiftUI

/// A symbol on a soft square or circle, before a row's name.
struct Tile: View {
  enum Shape {
    case square
    case circle
  }

  let symbol: String
  var side = ControlLayout.tile
  var iconSize = ControlLayout.tileIcon
  var shape = Shape.circle
  var background = Palette.fill
  var foreground = Color.primary

  var body: some View {
    Image(systemName: symbol)
      .font(.system(size: iconSize))
      .foregroundStyle(foreground)
      .frame(width: side, height: side)
      .background(background, in: RoundedRectangle(cornerRadius: shape == .circle ? side / 2 : Radius.tile))
      .accessibilityHidden(true)
  }
}

#if DEBUG
  #Preview("Circle and square") {
    HStack {
      Tile(symbol: "display")
      Tile(symbol: "laptopcomputer", shape: .square)
    }
    .padding()
  }
#endif
