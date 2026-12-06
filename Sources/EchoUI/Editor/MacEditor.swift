import SwiftUI

/// The editor of a Mac's name and icon, in a popover: the Mac drawn large as it will show, its name with who sees it,
/// the icons to choose from, and Reset, Cancel and Save. The name's field takes the keys as it opens; Return saves,
/// Esc cancels.
struct MacEditor: View {
  let editor: MacEditorState
  let send: (MacEditorEvent) -> Void
  @FocusState private var nameFocused: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(spacing: EditorLayout.gap) {
      Image(systemName: editor.icon.symbol)
        .resizable()
        .scaledToFit()
        .fontWeight(.thin)
        // Not `.secondary`, which turns vibrant on glass and takes the colour of what is behind.
        .foregroundStyle(Palette.device)
        .contentTransition(iconChange)
        .frame(width: EditorLayout.figure, height: EditorLayout.figure)
        .accessibilityHidden(true)
      VStack(spacing: EditorLayout.noteGap) {
        TextField(
          editor.nameLabel,
          text: Binding(get: { editor.name }, set: { send(.name($0)) }),
          prompt: Text(editor.placeholder)
        )
        .textFieldStyle(.plain)
        .font(Typography.name)
        .padding(.horizontal, Spacing.s)
        .frame(height: ControlLayout.largeButton)
        .background(Palette.fill, in: RoundedRectangle(cornerRadius: Radius.tile))
        .multilineTextAlignment(.center)
        .focused($nameFocused)
        .accessibilityHint(editor.placeholder)
        // With Cancel's shortcut below, Esc says Cancel before the popover closes itself, which would keep the draft;
        // tried in the popover, either alone lost Esc to the closing.
        .onExitCommand { send(.cancel) }
        Text(editor.note)
          .font(Typography.caption)
          .foregroundStyle(.secondary)
      }
      HStack(spacing: EditorLayout.choiceGap) {
        ForEach(editor.choices) { choice in
          IconChoice(symbol: choice.icon.symbol, name: choice.name, isSelected: choice.isSelected) {
            send(.icon(choice.icon))
          }
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(editor.iconsLabel)
      HStack(spacing: Spacing.s) {
        Button(editor.reset) { send(.reset) }
          .buttonStyle(.capsule(.quiet, .large))
          .disabled(!editor.canReset)
        Spacer(minLength: 0)
        Button(editor.cancel) { send(.cancel) }
          .buttonStyle(.capsule(.quiet, .large))
          .keyboardShortcut(.cancelAction)
        Button(editor.save) { send(.save) }
          .buttonStyle(.capsule(.quietDefault, .large))
          .keyboardShortcut(.defaultAction)
      }
      .padding(.top, EditorLayout.buttonsGap)
    }
    .padding(EditorLayout.padding)
    .frame(width: EditorLayout.width)
    .animation(Motion.strong(Motion.crossFade), value: editor.icon)
    .onAppear { nameFocused = true }
  }

  private var iconChange: ContentTransition {
    reduceMotion ? .opacity : .symbolEffect(.replace)
  }
}

#if DEBUG
  #Preview("Named, and its own name, light and dark") {
    HStack(spacing: Spacing.l) {
      ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
        VStack(spacing: Spacing.l) {
          MacEditor(editor: PreviewStates.editorNamed) { _ in }
          MacEditor(editor: PreviewStates.editorOwnName) { _ in }
        }
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.panel))
        .padding(Spacing.l)
        .background(Palette.card)
        .environment(\.colorScheme, scheme)
      }
    }
  }
#endif
