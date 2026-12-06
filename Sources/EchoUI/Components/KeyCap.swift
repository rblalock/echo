import SwiftUI

/// A key or shortcut written as a small cap in a line of words, such as ⌘ Esc in the control hint.
struct KeyCap: View {
  let keys: String

  var body: some View {
    Text(keys)
      .font(Typography.keyCap)
      .tracking(ControlLayout.keyTracking)
      .padding(.horizontal, ControlLayout.keyCapPadding)
      .frame(height: ControlLayout.keyCap)
      // A fill that follows the appearance, so the cap shows in light and dark.
      .background(.quaternary, in: RoundedRectangle(cornerRadius: ControlLayout.keyCapRadius))
  }
}

#if DEBUG
  #Preview("The control shortcut") {
    KeyCap(keys: PreviewStates.controlling.controlNote.keys)
      .padding()
  }
#endif
