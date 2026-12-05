import SwiftUI

/// The Mac using this one, tinted blue, with Stop, and what this Mac can't give it under its detail.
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
        if let fix = person.fix {
          Text(fix)
            .font(Typography.caption)
            .lineSpacing(Typography.captionLeading)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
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

  #Preview("Watching only, with the fix") {
    if let person = PreviewStates.panelWatchingOnly.person {
      PanelPersonRow(person: person) {}
        .frame(width: PanelLayout.width)
        .padding()
    }
  }

  #Preview("Watching only, with the fix, dark") {
    if let person = PreviewStates.panelWatchingOnly.person {
      PanelPersonRow(person: person) {}
        .frame(width: PanelLayout.width)
        .padding()
        .preferredColorScheme(.dark)
    }
  }
#endif
