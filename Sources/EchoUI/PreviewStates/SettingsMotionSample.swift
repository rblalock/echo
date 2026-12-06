#if DEBUG
  import SwiftUI

  /// Settings' motion, to watch in a preview: turn the sections, which change at once, and fold the sidebar away and
  /// back, as the window would.
  struct SettingsMotionSample: View {
    @State private var state = PreviewStates.settingsHome

    var body: some View {
      SettingsView(state: state, send: apply)
        .frame(width: SettingsLayout.size.width, height: SettingsLayout.size.height)
    }

    private func apply(_ event: SettingsEvent) {
      switch event {
      case .toggleSidebar:
        state.sidebar.mode = state.sidebar.mode == .hidden ? .shown : .hidden
      case .choose(let section):
        let mode = state.sidebar.mode
        state = PreviewStates.settings(section)
        state.sidebar.mode = mode
      default:
        break
      }
    }
  }
#endif
