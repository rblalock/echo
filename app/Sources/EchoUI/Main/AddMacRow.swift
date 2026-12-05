import SwiftUI

/// "Add a Mac…", the last of the sidebar's Macs: a plus in a dashed ring where a Mac's tile stands.
struct AddMacRow: View {
  let title: String
  let isSelected: Bool
  let choose: () -> Void

  var body: some View {
    SidebarRow(isSelected: isSelected, choose: choose) {
      HStack(spacing: MainLayout.iconGap) {
        Image(systemName: "plus")
          .font(.system(size: MainLayout.addPlus, weight: .semibold))
          .frame(width: ControlLayout.tile, height: ControlLayout.tile)
          .overlay {
            Circle()
              .strokeBorder(
                Palette.addRing,
                style: StrokeStyle(lineWidth: MainLayout.addRing, dash: MainLayout.addDash)
              )
          }
          .accessibilityHidden(true)
        Text(title)
          .font(Typography.name)
      }
      .foregroundStyle(.secondary)
    }
  }
}

#if DEBUG
  #Preview("At rest and selected") {
    VStack(spacing: MainLayout.rowGap) {
      AddMacRow(title: "Add a Mac…", isSelected: false) {}
      AddMacRow(title: "Add a Mac…", isSelected: true) {}
    }
    .padding(MainLayout.sidebarInset)
    .frame(width: MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
  }

  #Preview("At rest and selected, dark") {
    VStack(spacing: MainLayout.rowGap) {
      AddMacRow(title: "Add a Mac…", isSelected: false) {}
      AddMacRow(title: "Add a Mac…", isSelected: true) {}
    }
    .padding(MainLayout.sidebarInset)
    .frame(width: MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
    .preferredColorScheme(.dark)
  }
#endif
