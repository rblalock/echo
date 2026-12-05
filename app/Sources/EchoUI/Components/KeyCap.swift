import SwiftUI

/// A key or shortcut written as a small cap, such as ⌘ Esc; lit in the accent's soft tint while it waits for a new one.
struct KeyCap: View {
  let keys: String
  var isLit = false

  var body: some View {
    Text(keys)
      .font(Typography.keyCap)
      .tracking(ControlLayout.keyTracking)
      .padding(.horizontal, ControlLayout.keyCapPadding)
      .frame(height: ControlLayout.keyCap)
      // A fill that follows the appearance, so the cap shows in light and dark.
      .background(
        isLit ? AnyShapeStyle(Palette.accentSoft) : AnyShapeStyle(.quaternary),
        in: RoundedRectangle(cornerRadius: ControlLayout.keyCapRadius)
      )
  }
}

#if DEBUG
  #Preview("The control shortcut") {
    VStack(spacing: Spacing.m) {
      KeyCap(keys: PreviewStates.settings.takeControl.keys)
      KeyCap(keys: PreviewStates.settingsRecording.takeControl.keys, isLit: true)
    }
    .padding()
  }
#endif
