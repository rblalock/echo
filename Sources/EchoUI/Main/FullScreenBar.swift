import SwiftUI

/// The header in the title bar macOS slides down with the menu bar while a visit's picture takes the screen: the
/// sidebar toggle at its leading edge, which macOS puts a gap after the window buttons, then the Mac's name and its
/// state, and at the trailing edge the controls and Disconnect, where they are in a window. It has no ground of its
/// own: the title bar's, made dark, is the one ground round the window buttons and it. Its parts sit on the window
/// buttons' line, in the band's top ``WindowChrome/titleBand``, however tall macOS makes the band.
public struct FullScreenBar: View {
  let state: MainState
  let send: (MainEvent) -> Void

  /// Creates the bar.
  ///
  /// - Parameters:
  ///   - state: What the window draws.
  ///   - send: Receives what the person does.
  public init(state: MainState, send: @escaping (MainEvent) -> Void) {
    self.state = state
    self.send = send
  }

  /// The view's content.
  public var body: some View {
    HStack(spacing: .zero) {
      SidebarToggle(words: state.sidebar.toggle, shown: state.sidebar.overlay, onStage: true) {
        send(.toggleSidebar)
      }
      CardHeader(header: state.header, leading: MainLayout.toggleClearance, hold: .zero, onStage: true, send: send)
    }
    .frame(maxHeight: .infinity, alignment: .top)
  }
}

#if DEBUG
  #Preview("Controlling, beside the window's header") {
    // The band's ground is the system's dark title bar ground; the window's own ground, dark, stands in for it.
    VStack(spacing: Spacing.l) {
      FullScreenBar(state: PreviewStates.mainFullScreen) { _ in }
        .frame(height: WindowChrome.titleBand)
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.colorScheme, .dark)
      CardHeader(
        header: PreviewStates.headerOnStage,
        leading: PreviewStates.headerBesideToggle,
        hold: .zero,
        onStage: false
      ) { _ in }
      .background(Palette.groundRecessed)
    }
    .frame(width: PreviewStates.mainSize.width)
  }
#endif
