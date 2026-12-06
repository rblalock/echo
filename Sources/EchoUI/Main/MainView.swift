import SwiftUI

/// The main window's content: the sidebar on the window's ground beside the card, which shows a Mac's page, a visit's
/// message or its picture. The picture is the caller's view, framed at ``MainState/pictureRoom``.
public struct MainView<Picture: View>: View {
  let state: MainState
  let send: (MainEvent) -> Void
  let picture: Picture

  /// Creates the window's content.
  ///
  /// - Parameters:
  ///   - state: What it draws.
  ///   - send: Receives what the person does.
  ///   - picture: The other Mac's picture, shown while the stage has it.
  public init(state: MainState, send: @escaping (MainEvent) -> Void, @ViewBuilder picture: () -> Picture) {
    self.state = state
    self.send = send
    self.picture = picture()
  }

  /// The view's content.
  public var body: some View {
    SidebarSplit(
      mode: state.sidebar.mode,
      overlay: state.sidebar.overlay,
      layout: state.layout,
      chromeShare: state.chromeShare,
      windowButtons: state.windowButtons,
      toggleWords: state.sidebar.toggle,
      toggle: { send(.toggleSidebar) },
      dismissOverlay: { send(.dismissSidebarOverlay) }
    ) { overCard in
      // Shown over the card, the editor is that copy's alone (``SidebarState/besideCard``).
      Sidebar(state: overCard ? state.sidebar : state.sidebar.besideCard, send: send)
    } card: { slide in
      Card(state: state, slide: slide, send: send, picture: picture)
    }
    .background(Palette.groundRecessed)
    .environment(\.hoverPaused, state.isResizing)
    .ignoresSafeArea()
  }
}

#if DEBUG
  #Preview("The sidebar over the card, narrow") {
    MainView(state: PreviewStates.mainNarrowOverCard) { _ in
    } picture: {
      PreviewStates.wallpaper
    }
    .frame(width: PreviewStates.narrowSize.width, height: PreviewStates.narrowSize.height)
  }

  #Preview("Every state") {
    ScrollView {
      VStack(spacing: Spacing.l) {
        ForEach(PreviewStates.mains, id: \.name) { sample in
          MainView(state: sample.state) { _ in
          } picture: {
            PreviewStates.wallpaper
          }
          .frame(width: PreviewStates.mainSize.width, height: PreviewStates.mainSize.height)
        }
      }
    }
    .frame(height: PreviewStates.mainSize.height)
  }

  #Preview("Every state, dark") {
    ScrollView {
      VStack(spacing: Spacing.l) {
        ForEach(PreviewStates.mains, id: \.name) { sample in
          MainView(state: sample.state) { _ in
          } picture: {
            PreviewStates.wallpaper
          }
          .frame(width: PreviewStates.mainSize.width, height: PreviewStates.mainSize.height)
        }
      }
    }
    .frame(height: PreviewStates.mainSize.height)
    .preferredColorScheme(.dark)
  }
#endif
