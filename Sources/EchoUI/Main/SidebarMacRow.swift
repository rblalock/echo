import SwiftUI

/// One of the other Macs in the sidebar, as the panel lists it, on a pill row; selected while its page shows. A
/// double-click or Rename in its menu renames it in place; Edit Name and Icon… opens the editor beside it.
struct SidebarMacRow: View {
  let mac: PanelMac
  let isSelected: Bool
  let editor: MacEditorState?
  /// "Rename" and "Edit Name and Icon…", in its menu.
  let rename: String
  let editLook: String
  let send: (MainEvent) -> Void

  var body: some View {
    row
      .contextMenu {
        Button(rename) { send(.edit(target, .inPlace)) }
        Button(editLook) { send(.edit(target, .onRow)) }
      }
      .macEditor(editor, for: target, at: .onRow, arrowEdge: .trailing) { send(.editor($0)) }
  }

  @ViewBuilder private var row: some View {
    if let editor, editor.shows(target, at: .inPlace) {
      MacRowLabel(symbol: mac.symbol, detail: mac.detail, dot: mac.dot?.color, isDimmed: mac.isDimmed) {
        RenameField(
          text: editor.name,
          placeholder: editor.placeholder,
          label: editor.nameLabel,
          change: { send(.editor(.name($0))) },
          save: { send(.editor(.save)) },
          cancel: { send(.editor(.cancel)) }
        )
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, MainLayout.rowInset)
      .frame(height: MainLayout.rowHeight)
      .background {
        if isSelected {
          PillSelection()
        }
      }
    } else {
      SidebarRow(isSelected: isSelected) {
        send(.select(.mac(mac.id)))
      } content: {
        MacRowLabel(symbol: mac.symbol, name: mac.name, detail: mac.detail, dot: mac.dot?.color, isDimmed: mac.isDimmed)
      }
      .accessibilityHint(mac.hint ?? "")
      .simultaneousGesture(renameOnDoubleClick)
    }
  }

  private var renameOnDoubleClick: some Gesture {
    TapGesture(count: 2)
      .onEnded { send(.edit(target, .inPlace)) }
  }

  private var target: EditTarget {
    .mac(mac.id)
  }
}

#if DEBUG
  #Preview("Each kind, one selected, one renamed in place") {
    let sidebar = PreviewStates.sidebarRenaming
    VStack(spacing: MainLayout.rowGap) {
      ForEach(sidebar.macs) { mac in
        SidebarMacRow(
          mac: mac,
          isSelected: sidebar.selected == .mac(mac.id),
          editor: sidebar.editor,
          rename: sidebar.rename,
          editLook: sidebar.editLook
        ) { _ in }
      }
    }
    .padding(MainLayout.sidebarInset)
    .frame(width: MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
  }

  #Preview("Each kind, one selected, dark") {
    let sidebar = PreviewStates.sidebarHome
    VStack(spacing: MainLayout.rowGap) {
      ForEach(PreviewStates.panelVisiting.macs) { mac in
        SidebarMacRow(
          mac: mac,
          isSelected: mac.id == "studio",
          editor: nil,
          rename: sidebar.rename,
          editLook: sidebar.editLook
        ) { _ in }
      }
    }
    .padding(MainLayout.sidebarInset)
    .frame(width: MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
    .preferredColorScheme(.dark)
  }
#endif
