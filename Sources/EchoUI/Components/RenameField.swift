import SwiftUI

/// A name changed where it shows, as Finder renames: it takes the keys as it appears, with the name selected; Return
/// keeps it, Esc puts it back, and clicking elsewhere keeps it. Its faint ground says the name is being changed,
/// without moving the name. Its owner ignores a keep or a put-back after the first: the field going away also loses the
/// keys.
struct RenameField: View {
  let text: String
  /// The Mac's own name, shown while the field is empty.
  let placeholder: String
  /// What VoiceOver calls the field.
  let label: String
  let change: (String) -> Void
  let save: () -> Void
  let cancel: () -> Void
  @FocusState private var focused: Bool

  var body: some View {
    TextField(label, text: Binding(get: { text }, set: { change($0) }), prompt: Text(placeholder))
      .textFieldStyle(.plain)
      .font(Typography.name)
      .padding(.horizontal, EditorLayout.renameInset)
      .background(Palette.fill, in: RoundedRectangle(cornerRadius: Radius.tile))
      .padding(.horizontal, -EditorLayout.renameInset)
      .focused($focused)
      .onSubmit(save)
      .onExitCommand(perform: cancel)
      .onAppear { focused = true }
      .onChange(of: focused) {
        if !focused {
          save()
        }
      }
  }
}

#if DEBUG
  #Preview("Renaming, and emptied") {
    VStack(alignment: .leading, spacing: Spacing.m) {
      let editor = PreviewStates.editorNamed
      RenameField(
        text: editor.name,
        placeholder: editor.placeholder,
        label: editor.nameLabel,
        change: { _ in },
        save: {}
      ) {}
      RenameField(text: "", placeholder: editor.placeholder, label: editor.nameLabel, change: { _ in }, save: {}) {}
    }
    .padding(Spacing.l)
    .frame(width: MainLayout.sidebarWidth)
  }
#endif
