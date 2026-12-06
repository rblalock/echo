import SwiftUI

/// The sidebar's content, straight on the window's ground under the window buttons: This Mac, the other Macs and "Add
/// a Mac…", scrolling when they don't fit, and the gear at its foot. Always laid out at its whole width, so hiding it
/// cuts it off rather than laying it out again.
struct Sidebar: View {
  let state: SidebarState
  let send: (MainEvent) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: MainLayout.rowGap) {
          heading(state.thisMac.heading)
          ThisMacRow(
            thisMac: state.thisMac,
            editor: state.editor,
            rename: state.rename,
            editLook: state.editLook,
            send: send
          )
          heading(state.macsHeading)
            .padding(.top, MainLayout.sectionGap - MainLayout.headingInset.top)
          if state.isLooking {
            LookingRow(title: state.lookingTitle)
          }
          ForEach(state.macs) { mac in
            SidebarMacRow(
              mac: mac,
              isSelected: state.selected == .mac(mac.id),
              editor: state.editor,
              rename: state.rename,
              editLook: state.editLook,
              send: send
            )
          }
          AddMacRow(title: state.add, isSelected: state.selected == .add) {
            send(.select(.add))
          }
        }
        .padding(.horizontal, MainLayout.sidebarInset)
      }
      .scrollBounceBehavior(.basedOnSize)
      Button {
        send(.panel(.settings))
      } label: {
        Image(systemName: "gearshape")
      }
      .buttonStyle(GlyphButtonStyle())
      .help(state.settings)
      .accessibilityLabel(state.settings)
      .padding(MainLayout.footInset)
    }
    .padding(.top, state.topBand)
    .frame(width: MainLayout.sidebarWidth)
    .frame(maxHeight: .infinity, alignment: .top)
  }

  private func heading(_ title: String) -> some View {
    Text(title)
      .font(Typography.section)
      .foregroundStyle(.secondary)
      .padding(MainLayout.headingInset)
      .accessibilityAddTraits(.isHeader)
  }
}

#if DEBUG
  #Preview("Every state") {
    ScrollView(.horizontal) {
      HStack(alignment: .top, spacing: 0) {
        ForEach(PreviewStates.sidebars, id: \.name) { sample in
          Sidebar(state: sample.state) { _ in }
            .frame(height: PreviewStates.mainSize.height)
            .background(Palette.groundRecessed)
        }
      }
    }
  }

  #Preview("Every state, dark") {
    ScrollView(.horizontal) {
      HStack(alignment: .top, spacing: 0) {
        ForEach(PreviewStates.sidebars, id: \.name) { sample in
          Sidebar(state: sample.state) { _ in }
            .frame(height: PreviewStates.mainSize.height)
            .background(Palette.groundRecessed)
        }
      }
    }
    .preferredColorScheme(.dark)
  }
#endif
