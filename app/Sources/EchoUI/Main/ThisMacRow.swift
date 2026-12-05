import SwiftUI

/// This Mac at the sidebar's top: its tile, its name, whether it is shared or what it needs, and the switch; under it
/// the Mac using it with Stop, and any problem.
struct ThisMacRow: View {
  let thisMac: ThisMacState
  let send: (MainEvent) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: MainLayout.rowGap) {
      HStack(spacing: MainLayout.iconGap) {
        Tile(symbol: thisMac.symbol)
        VStack(alignment: .leading, spacing: Typography.lineGap) {
          Text(thisMac.name)
            .font(Typography.name)
          line
        }
        .lineLimit(1)
        Spacer(minLength: 0)
        Toggle(thisMac.shareLabel, isOn: Binding(get: { thisMac.isSharing }, set: { send(.panel(.share($0))) }))
          .toggleStyle(.switch)
          .controlSize(.small)
          .labelsHidden()
      }
      .padding(.horizontal, MainLayout.rowInset)
      .frame(height: MainLayout.rowHeight)
      if let person = thisMac.person {
        PanelPersonRow(person: person) { send(.panel(.stop)) }
      }
      if let callout = thisMac.callout {
        PanelCalloutView(callout: callout) { send(.panel($0)) }
      }
      if let problem = thisMac.problemLine {
        Label(problem, systemImage: "exclamationmark.triangle.fill")
          .font(Typography.caption)
          .foregroundStyle(.secondary)
          .symbolRenderingMode(.multicolor)
          .padding(.horizontal, MainLayout.rowInset)
      }
    }
  }

  // What it needs is a link to where it is fixed; otherwise its line only says whether it is shared.
  @ViewBuilder private var line: some View {
    if thisMac.needsFix {
      Button(thisMac.line) { send(.fixSharing) }
        .buttonStyle(.plain)
        .font(Typography.caption)
        .foregroundStyle(Palette.waiting)
    } else {
      Text(thisMac.line)
        .font(Typography.caption)
        .foregroundStyle(.secondary)
    }
  }
}

#if DEBUG
  #Preview("Shared, used, and needing a fix") {
    VStack(spacing: Spacing.l) {
      ThisMacRow(thisMac: PreviewStates.thisMacShared) { _ in }
      ThisMacRow(thisMac: PreviewStates.thisMacUsed) { _ in }
      ThisMacRow(thisMac: PreviewStates.thisMacNeedsRecording) { _ in }
      ThisMacRow(thisMac: PreviewStates.thisMacCantStart) { _ in }
    }
    .padding(MainLayout.sidebarInset)
    .frame(width: MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
  }

  #Preview("Not shared, and watched only, dark") {
    VStack(spacing: Spacing.l) {
      ThisMacRow(thisMac: PreviewStates.thisMacNotShared) { _ in }
      ThisMacRow(thisMac: PreviewStates.thisMacCantControl) { _ in }
    }
    .padding(MainLayout.sidebarInset)
    .frame(width: MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
    .preferredColorScheme(.dark)
  }
#endif
