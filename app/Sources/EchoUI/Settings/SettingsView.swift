import SwiftUI

/// Settings: a sidebar of panes that always shows, as in System Settings, and the chosen pane, titled in the title bar.
public struct SettingsView: View {
  let state: SettingsState
  let send: (SettingsEvent) -> Void
  // The list selects by id, so the chosen pane is kept by its id.
  @State private var chosen: SettingsPane.ID? = SettingsPane.sharing.id
  @State private var columns = NavigationSplitViewVisibility.all

  private var pane: SettingsPane {
    chosen.flatMap(SettingsPane.init) ?? .sharing
  }

  /// Creates Settings.
  public init(state: SettingsState, send: @escaping (SettingsEvent) -> Void) {
    self.state = state
    self.send = send
  }

  /// The view's content.
  public var body: some View {
    NavigationSplitView(columnVisibility: $columns) {
      List(SettingsPane.allCases, selection: $chosen) { item in
        Label(state.paneTitles[item] ?? item.rawValue, systemImage: item.symbol)
      }
      .listStyle(.sidebar)
      .navigationSplitViewColumnWidth(SettingsLayout.sidebar)
      .toolbar(removing: .sidebarToggle)
    } detail: {
      SettingsPaneView(pane: pane, state: state, send: send)
        .navigationTitle(state.paneTitles[pane] ?? "")
    }
    // Five panes need no room for more: the sidebar never folds away.
    .onChange(of: columns) {
      columns = .all
    }
    .frame(width: SettingsLayout.width, height: SettingsLayout.height)
  }
}

#if DEBUG
  #Preview("Settings") {
    SettingsView(state: PreviewStates.settings) { _ in }
  }

  #Preview("Settings, dark") {
    SettingsView(state: PreviewStates.settings) { _ in }
      .preferredColorScheme(.dark)
  }
#endif
