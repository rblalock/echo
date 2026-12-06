import SwiftUI

/// A name changed where it shows, as Finder renames: it takes the keys as it appears, with the name selected; Return
/// keeps it, Esc puts it back, and clicking elsewhere keeps it. The words stay where the name was, in the same font,
/// in a small field that hugs them and grows as they do, up to the row's room. Its owner ignores a keep or a put-back
/// after the first: the field going away also loses the keys.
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
    // The words, unseen, give the field its width, cut to the row's room as a name in it would be.
    Text(shown)
      .font(Typography.name)
      .lineLimit(1)
      .hidden()
      .overlay(alignment: .leading) {
        TextField(label, text: Binding(get: { text }, set: { change($0) }), prompt: Text(placeholder))
          .textFieldStyle(.plain)
          .font(Typography.name)
          .focused($focused)
          .onSubmit(save)
          .onExitCommand(perform: cancel)
      }
      .padding(EditorLayout.renameInset)
      .background(FieldGround())
      .padding(-EditorLayout.renameInset)
      .onAppear { focused = true }
      .onChange(of: focused) {
        if !focused {
          save()
        }
      }
  }

  // What the field holds, or the Mac's own name while it is empty.
  private var shown: String {
    text.isEmpty ? placeholder : text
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
