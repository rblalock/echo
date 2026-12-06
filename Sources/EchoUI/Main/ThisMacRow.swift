import SwiftUI

/// This Mac at the sidebar's top: its tile, its name, whether it is shared or what it needs, and the switch; under it
/// the Mac using it with Stop, and any problem. A double-click on its name or Rename in its menu renames it in place;
/// Edit Name and Icon… opens the editor beside it.
struct ThisMacRow: View {
  let thisMac: ThisMacState
  let editor: MacEditorState?
  /// "Rename" and "Edit Name and Icon…", in its menu.
  let rename: String
  let editLook: String
  let send: (MainEvent) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: MainLayout.rowGap) {
      HStack(spacing: MainLayout.iconGap) {
        Tile(symbol: thisMac.symbol)
        VStack(alignment: .leading, spacing: Typography.lineGap) {
          name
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
      .contentShape(Rectangle())
      .contextMenu {
        Button(rename) { send(.edit(.thisMac, .inPlace)) }
        Button(editLook) { send(.edit(.thisMac, .onRow)) }
      }
      .macEditor(editor, for: .thisMac, at: .onRow, arrowEdge: .trailing) { send(.editor($0)) }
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

  @ViewBuilder private var name: some View {
    if let editor, editor.shows(.thisMac, at: .inPlace) {
      RenameField(
        text: editor.name,
        placeholder: editor.placeholder,
        label: editor.nameLabel,
        change: { send(.editor(.name($0))) },
        save: { send(.editor(.save)) },
        cancel: { send(.editor(.cancel)) }
      )
    } else {
      Text(thisMac.name)
        .font(Typography.name)
        .onTapGesture(count: 2) { send(.edit(.thisMac, .inPlace)) }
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
  @MainActor
  private func row(_ thisMac: ThisMacState, editor: MacEditorState? = nil) -> ThisMacRow {
    let sidebar = PreviewStates.sidebarHome
    return ThisMacRow(thisMac: thisMac, editor: editor, rename: sidebar.rename, editLook: sidebar.editLook) { _ in }
  }

  #Preview("Shared, used, needing a fix, and renamed in place") {
    VStack(spacing: Spacing.l) {
      row(PreviewStates.thisMacShared)
      row(PreviewStates.thisMacUsed)
      row(PreviewStates.thisMacNeedsRecording)
      row(PreviewStates.thisMacCantStart)
      row(PreviewStates.thisMacShared, editor: PreviewStates.editorThisMacInPlace)
    }
    .padding(MainLayout.sidebarInset)
    .frame(width: MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
  }

  #Preview("Not shared, and watched only, dark") {
    VStack(spacing: Spacing.l) {
      row(PreviewStates.thisMacNotShared)
      row(PreviewStates.thisMacCantControl)
    }
    .padding(MainLayout.sidebarInset)
    .frame(width: MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
    .preferredColorScheme(.dark)
  }
#endif
