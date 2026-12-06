import SwiftUI

/// What a name's field stands on, in place in its row and in the editor alike: the control face with a hairline, in
/// small rounded corners.
struct FieldGround: View {
  var body: some View {
    RoundedRectangle(cornerRadius: Radius.field)
      .fill(Palette.segment)
      .strokeBorder(Palette.controlStroke, lineWidth: ControlLayout.hairline)
  }
}

#if DEBUG
  #Preview("Light and dark") {
    HStack(spacing: 0) {
      ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
        Text(PreviewStates.editorNamed.name)
          .font(Typography.name)
          .padding(EditorLayout.renameInset)
          .background(FieldGround())
          .padding(Spacing.l)
          .background(Palette.groundRecessed)
          .environment(\.colorScheme, scheme)
      }
    }
  }
#endif
