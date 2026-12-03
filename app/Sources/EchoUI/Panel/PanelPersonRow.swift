import SwiftUI

/// The Mac using this one, tinted blue, with Stop.
struct PanelPersonRow: View {
  let person: PanelPerson
  let stop: () -> Void

  var body: some View {
    HStack(spacing: PanelLayout.rowGap) {
      Tile(symbol: person.symbol, background: .accentColor, foreground: Palette.onAccent)
      VStack(alignment: .leading, spacing: Typography.lineGap) {
        Text(person.name)
          .font(Typography.name)
        Text(person.detail)
          .font(Typography.caption)
      }
      Spacer(minLength: 0)
      Button(person.stop, action: stop)
        .buttonStyle(.capsule)
    }
    .padding(PanelLayout.rowPadding)
    .background(Palette.accentSoft, in: RoundedRectangle(cornerRadius: Radius.row))
  }
}

#if DEBUG
  #Preview("Controlling, dark") {
    if let person = PreviewStates.panelInUse.person {
      PanelPersonRow(person: person) {}
        .frame(width: PanelLayout.width)
        .padding()
        .preferredColorScheme(.dark)
    }
  }
#endif
