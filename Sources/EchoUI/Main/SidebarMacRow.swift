import SwiftUI

/// One of the other Macs in the sidebar, as the panel lists it, on a pill row; selected while its page shows.
struct SidebarMacRow: View {
  let mac: PanelMac
  let isSelected: Bool
  let choose: () -> Void

  var body: some View {
    SidebarRow(isSelected: isSelected, choose: choose) {
      MacRowLabel(symbol: mac.symbol, name: mac.name, detail: mac.detail, dot: mac.dot?.color, isDimmed: mac.isDimmed)
    }
    .accessibilityHint(mac.hint ?? "")
  }
}

#if DEBUG
  #Preview("Each kind, one selected") {
    VStack(spacing: MainLayout.rowGap) {
      ForEach(PreviewStates.panelVisiting.macs) { mac in
        SidebarMacRow(mac: mac, isSelected: mac.id == "studio") {}
      }
    }
    .padding(MainLayout.sidebarInset)
    .frame(width: MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
  }

  #Preview("Each kind, one selected, dark") {
    VStack(spacing: MainLayout.rowGap) {
      ForEach(PreviewStates.panelVisiting.macs) { mac in
        SidebarMacRow(mac: mac, isSelected: mac.id == "studio") {}
      }
    }
    .padding(MainLayout.sidebarInset)
    .frame(width: MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
    .preferredColorScheme(.dark)
  }
#endif
