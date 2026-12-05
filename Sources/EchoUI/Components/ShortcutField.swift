import SwiftUI

/// A shortcut as a key cap that records a new one when clicked, lit while it waits.
struct ShortcutField: View {
  let keys: String
  let isRecording: Bool
  let label: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      KeyCap(keys: keys, isLit: isRecording)
    }
    .buttonStyle(.plain)
    .animation(Motion.strong(Motion.crossFade), value: isRecording)
    .accessibilityLabel(label)
    .accessibilityValue(keys)
  }
}

#if DEBUG
  #Preview("Shortcut field") {
    VStack(spacing: Spacing.m) {
      ShortcutField(keys: PreviewStates.settings.takeControl.keys, isRecording: false, label: "Shortcut") {}
      ShortcutField(keys: PreviewStates.settingsRecording.takeControl.keys, isRecording: true, label: "Shortcut") {}
    }
    .padding()
  }
#endif
