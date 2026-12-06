import SwiftUI

/// Settings, in the main window's own parts: the sections in a sidebar that folds away with the toggle beside the
/// window buttons, on the window's ground, and the chosen section's page on the card beside it, under the title band's
/// "Settings / Section". A section turns at once, with no motion.
public struct SettingsView: View {
  let state: SettingsState
  let send: (SettingsEvent) -> Void

  /// Creates Settings.
  ///
  /// - Parameters:
  ///   - state: What it draws.
  ///   - send: Receives what the person does.
  public init(state: SettingsState, send: @escaping (SettingsEvent) -> Void) {
    self.state = state
    self.send = send
  }

  /// The view's content.
  public var body: some View {
    SidebarSplit(
      mode: state.sidebar.mode,
      windowButtons: state.windowButtons,
      toggleWords: state.sidebar.toggle,
      toggle: { send(.toggleSidebar) }
    ) { _ in
      SettingsSidebar(state: state.sidebar, send: send)
    } card: { slide in
      SettingsCard(state: state, slide: slide, send: send)
    }
    .background(Palette.groundRecessed)
    .ignoresSafeArea()
  }
}

#if DEBUG
  #Preview("Every section") {
    ScrollView {
      VStack(spacing: Spacing.l) {
        ForEach(PreviewStates.settingsSections, id: \.name) { sample in
          SettingsView(state: sample.state) { _ in }
            .frame(width: SettingsLayout.size.width, height: SettingsLayout.size.height)
        }
      }
    }
    .frame(height: SettingsLayout.size.height)
  }

  #Preview("Every section, dark") {
    ScrollView {
      VStack(spacing: Spacing.l) {
        ForEach(PreviewStates.settingsSections, id: \.name) { sample in
          SettingsView(state: sample.state) { _ in }
            .frame(width: SettingsLayout.size.width, height: SettingsLayout.size.height)
        }
      }
    }
    .frame(height: SettingsLayout.size.height)
    .preferredColorScheme(.dark)
  }

  #Preview("The sidebar folded away") {
    SettingsView(state: PreviewStates.settingsFolded) { _ in }
      .frame(width: SettingsLayout.size.width, height: SettingsLayout.size.height)
  }

  #Preview("Sections and the sidebar, as the window turns them") {
    SettingsMotionSample()
  }
#endif
